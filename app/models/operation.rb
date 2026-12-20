# == Schema Information
#
# Table name: operations
#
#  id         :integer          not null, primary key
#  note       :string
#  sign       :string           not null
#  amount     :decimal(12, 2)   not null
#  type_id    :integer          not null
#  user_id    :integer          not null
#  date       :date             not null
#  year       :integer          not null
#  month      :integer          not null
#  day        :integer          not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  raw_note   :text
#

class Operation < ApplicationRecord
  include Repeatable
  set_start_date :date
  belongs_to :type, touch: true
  belongs_to :user, touch: true
  belongs_to :account, optional: true, touch: true
  # set when the operation was realized from a recurrence rule (planned occurrence confirmed)
  # touch: keeps the master's cache fresh when a child is created/destroyed (realize, materialize)
  belongs_to :source_operation, class_name: "Operation", optional: true, touch: true
  has_many :realized_operations, class_name: "Operation", foreign_key: :source_operation_id, dependent: :nullify
  has_many :operation_withdrawals, dependent: :destroy
  has_many :withdrawals, through: :operation_withdrawals

  # Keep the jbuilder caches fresh when the operation itself changes: the
  # linked withdrawals (their JSON embeds remaining) and the other operations
  # linked to the same withdrawals (their JSON embeds the withdrawals' remaining)
  after_save :touch_withdrawals_and_siblings
  after_create :create_auto_withdrawal_for_cash_income
  before_destroy :collect_auto_withdrawal_ids, prepend: true
  after_destroy :destroy_orphaned_auto_withdrawals

  def touch_withdrawals_and_siblings
    ids = withdrawal_ids
    return if ids.empty?

    Withdrawal.where(id: ids).find_each do |w|
      w.sync_complete_flag!
      w.touch
    end
    Operation.joins(:operation_withdrawals)
             .where(operation_withdrawals: { withdrawal_id: ids })
             .where.not(id: id)
             .update_all(updated_at: Time.current)
  end

  validates :note, length: { maximum: 4000 }, presence: false
  validates :sign, presence: true
  validates :amount, presence: true
  validates :type_id, presence: true
  validates :user_id, presence: true
  validates :date, presence: true
  # account is required for new operations; existing ones keep their account on update
  validates :account_id, presence: true, on: :create

  validate :type_must_be_enabled
  validate :withdrawals_must_be_spendable
  validate :account_cannot_be_removed, on: :update
  validate :account_balance_stays_non_negative
  before_validation :auto_link_cash_withdrawals_fifo, on: :create

  def type_must_be_enabled
    return unless will_save_change_to_type_id? && type && type.disabled == true

    errors.add(:type_id, "categoria disattivata")
  end

  def account_cannot_be_removed
    return unless account_id.blank? && account_id_was.present?

    errors.add(:account_id, "non puoi rimuovere il conto dall'operazione")
  end

  # Debits on an account must not drive its balance below zero, unless the
  # account allows negative balances.
  def account_balance_stays_non_negative
    return if sign != "-" || account_id.blank? || date.blank? || amount.blank?

    account = Account.find_by(id: account_id)
    return if account.nil? || account.allow_negative?
    return if date < account.opening_date

    projected = account.balance(date) - amount.to_f
    projected += amount.to_f if persisted? && account_id == account_id_was
    errors.add(:account_id, "saldo del conto insufficiente") if projected.negative?
  end

  # From the account's opening_date on, cash movements are tracked via transfers
  # and the account balance; the old withdrawal link/auto-withdrawal stays for
  # the pre-opening history only.
  def cash_new_flow?
    account&.cash? && date.present? && account.opening_date.present? && date >= account.opening_date
  end

  # Expenses: withdrawals must exist, same user, not complete, and cover the
  # amount (rows locked to avoid deadlocks). Incomes may link one existing
  # withdrawal with matching amount, not already linked to another income.
  def withdrawals_must_be_spendable
    all_ids = withdrawal_ids.uniq
    return if all_ids.blank?

    selected = Withdrawal.where(id: all_ids).lock.order(:id).to_a
    if selected.size != all_ids.size
      errors.add(:withdrawal_ids, "prelievo non trovato")
      return
    end
    already_linked_ids = persisted? ? OperationWithdrawal.where(operation_id: id).pluck(:withdrawal_id).to_set : Set.new
    income_linked_ids = OperationWithdrawal.linked_to_income(except_operation_id: id).pluck(:withdrawal_id).to_set
    selected.each do |w|
      if w.user_id != user_id
        errors.add(:withdrawal_ids, "prelievo di un altro utente")
        next
      end
      errors.add(:withdrawal_ids, "il prelievo non corrisponde all'importo dell'entrata") if sign == "+" && w.amount != amount
      # existing links may stay even if the withdrawal became complete in the meantime
      next if already_linked_ids.include?(w.id)

      errors.add(:withdrawal_ids, "prelievo completo") if w.complete?
      next unless sign == "+"

      errors.add(:withdrawal_ids, "prelievo già associato a un'altra entrata") if income_linked_ids.include?(w.id)
    end
    return if errors[:withdrawal_ids].any?

    if sign == "+" && all_ids.size > 1
      errors.add(:withdrawal_ids, "un'entrata può collegare un solo prelievo")
      return
    end
    return unless sign == "-"

    remaining = selected.sum { |w| w.remaining_amount(except: self).to_f }
    return unless remaining < amount.to_f

    errors.add(:withdrawal_ids, "i prelievi selezionati non coprono l'importo")
  end

  scope :by_month_and_sign, lambda { |year, month, sign|
    by_month(year, month).joins(:type, :user).where(sign: sign).order("types.name ASC, users.name ASC, operations.day ASC")
  }

  scope :by_month, ->(year, month) { where(year: year, month: month) }

  scope :tot_operations_per_type_per_year, lambda { |year|
    select("*, sum(amount) sum_amount, master_types_types.name types_name").joins(:type).merge(Type.joins(:master_type)).order("master_types_types.name ASC").group("master_types_types.id").where(year: year)
  }

  def self.maximum_update(year)
    if year.blank?
      Operation.maximum(:updated_at)
    else
      Operation.where(year: year).maximum(:updated_at)
    end
  end

  # like cache_stamp but scoped to a year, for year-scoped cache keys
  def self.cache_stamp_for(year)
    scope = year.blank? ? all : where(year: year)
    [scope.count, scope.maximum(:id), scope.maximum(:updated_at)&.to_i]
  end

  # A type with at least one debit is a spending category: its credits are
  # reimbursements/refunds, not income. Only pure-credit types count as income.
  # Inactive types still count historically — they are only blocked for new operations.
  def self.spending_type_ids
    Type.joins(:operations).where(operations: { sign: "-" }).distinct.pluck(:id)
  end

  # Trailing 12 months: the window ends in the current month when it already
  # has income booked, otherwise in the previous month (a partial month
  # without income would lower the average).
  def self.avg_monthly_income_12m(today, spending_type_ids)
    cy = today.year
    cm = today.month
    has_income_this_month = where(sign: "+").where.not(type_id: spending_type_ids)
                                            .where(year: cy, month: cm).exists?
    end_year, end_month = if has_income_this_month
                            [cy, cm]
                          else
                            (cm == 1 ? [cy - 1, 12] : [cy, cm - 1])
                          end
    end_idx = end_year * 12 + end_month
    income_12m = where(sign: "+").where.not(type_id: spending_type_ids)
                                 .where("year * 12 + month BETWEEN ? AND ?", end_idx - 11, end_idx).sum(:amount)
    (income_12m / 12.0).round(2)
  end

  # Consolidated years use the average over the 12 months of that year;
  # current and future years use the trailing 12 months.
  def self.year_income_ref(year, today, spending_type_ids)
    if year < today.year
      income = where(year: year, sign: "+").where.not(type_id: spending_type_ids).sum(:amount)
      (income / 12.0).round(2)
    else
      avg_monthly_income_12m(today, spending_type_ids)
    end
  end

  # Virtual (unsaved) occurrences of all active recurrence rules between
  # from_date and to_date inclusive, flagged planned with recurrence_master_id.
  # Dates already realized as real operations are skipped unless include_realized.
  def self.planned_occurrences(from_date:, to_date:, include_realized: false)
    rules = RecurrenceRule.where(active: true).includes(:operation).to_a
    return [] if rules.empty?

    masters = where(id: rules.map(&:operation_id)).includes(:type, :user, :account).index_by(&:id)
    realized = include_realized ? Set.new : realized_occurrence_keys
    rules.flat_map do |rule|
      master = masters[rule.operation_id]
      next [] unless master

      Repeatable.occurrence_dates(rule.rule, master.start_date, to_date).filter_map do |d|
        next nil if d < from_date
        next nil if realized.include?([master.id, d])

        occ = master.dup
        # dup drops the loaded association targets: reattach them to avoid N+1 in the views
        occ.type = master.type
        occ.user = master.user
        occ.account = master.account
        occ.date = d
        occ.year = d.year
        occ.month = d.month
        occ.day = d.day
        occ.planned = true
        occ.recurrence_master_id = master.id
        occ
      end
    end
  end

  # [source_operation_id, date] pairs already realized as real operations
  def self.realized_occurrence_keys
    where.not(source_operation_id: nil).pluck(:source_operation_id, :date).map { |mid, d| [mid, d] }.to_set
  end

  # Net amount with sign: debits negative, credits positive
  def self.signed_amount(o)
    o.sign == "-" ? o.amount.to_f : -o.amount.to_f
  end

  # Planned occurrences of one side: spending (debits of spending types) or
  # income (credits of pure-credit types)
  def self.planned_of_kind(ops, spending_ids, kind)
    ops.select do |o|
      if kind == :spending
        o.sign == "-" && spending_ids.include?(o.type_id)
      else
        o.sign == "+" && !spending_ids.include?(o.type_id)
      end
    end
  end

  # Operations whose date falls inside the month starting at month_start
  def self.in_month(ops, month_start)
    month_end = month_start.end_of_month
    ops.select { |o| o.date >= month_start && o.date <= month_end }
  end

  # True when the period is entirely in the future (planned occurrences apply)
  def self.future_period?(year, month, today = Date.current)
    month ? (year > today.year || (year == today.year && month > today.month)) : year > today.year
  end

  # ActionCable payload shared by create/update/realize/materialize
  def self.broadcast_change(op, method)
    payload = op.as_json(include: { type: { only: %i[id name spending_roof spending_limit] }, user: { only: %i[id name] },
                                    account: { only: %i[id name iban kind] } })
    ActionCable.server.broadcast "operations",
                                 { message: payload.merge("has_recurrence_rule" => op.recurrence_rule.present?), method: method, max: op.updated_at.to_i,
                                   year: op.year }
  end

  # Turns every occurrence of an active rule whose date has passed (<= today)
  # into a real operation linked to its master (source_operation_id), unless
  # already realized. Occurrences that fail validation are skipped, so this is
  # safe to call on reads. Returns the created operations.
  def self.materialize_due!(today = Date.current)
    created = []
    rules = RecurrenceRule.where(active: true).includes(:operation).to_a
    return created if rules.empty?

    realized = realized_occurrence_keys
    rules.each do |rule|
      master = rule.operation
      next unless master

      Repeatable.occurrence_dates(rule.rule, master.start_date, today).each do |d|
        next if realized.include?([master.id, d])

        op = new(
          note: master.note, raw_note: master.raw_note, sign: master.sign, amount: master.amount,
          type_id: master.type_id, user_id: master.user_id, account_id: master.account_id,
          date: d, source_operation_id: master.id
        )
        begin
          if op.save
            created << op
            broadcast_change(op, "create")
          end
        rescue ActiveRecord::RecordNotUnique
          next
        end
      end
    end
    created
  end

  def self.planned_spending(ops, spending_type_ids)
    ops.select { |o| spending_type_ids.include?(o.type_id) }.sum { |o| signed_amount(o) }
  end

  def self.planned_entry(o)
    { id: nil, master_id: o.recurrence_master_id, planned: true, date: o.date.iso8601,
      year: o.year, month: o.month, day: o.day, amount: o.amount.to_f, sign: o.sign,
      type_id: o.type_id, note: o.note }
  end

  def self.planned_by_type(ops, spending_type_ids)
    groups = ops.select { |o| spending_type_ids.include?(o.type_id) }
                .group_by(&:type_id)
                .transform_values { |list| list.sum { |o| signed_amount(o) } }
    names = Type.where(id: groups.keys).index_by(&:id)
    groups.map { |type_id, amount| { type_id: type_id, name: names[type_id]&.name || "Altro", amount: amount.round(2) } }
          .sort_by { |row| -row[:amount] }
  end

  # Ready-to-render card data for the year/month pages. A month summary
  # compares the month against the income reference of its year; a year
  # summary compares the year against the total income of that year.
  # Future periods also include the virtual planned occurrences.
  def self.period_summary(year:, month: nil, today: Date.current)
    year = year.to_i
    month = month.to_i if month
    ids = spending_type_ids
    ref = year_income_ref(year, today, ids)
    future = future_period?(year, month, today)
    if month
      relation = by_month(year, month)
      income_ref = ref
    else
      relation = where(year: year)
      income_ref = where(year: year, sign: "+").where.not(type_id: ids).sum(:amount)
    end
    total = net_spending(relation, ids)
    planned = []
    if future
      from = month ? Date.new(year, month, 1) : Date.new(year, 1, 1)
      to = month ? from.end_of_month : Date.new(year, 12, 31)
      planned = planned_occurrences(from_date: from, to_date: to)
      total += planned_spending(planned, ids)
    end
    {
      year: year,
      month: month,
      consolidated: year < today.year,
      spending: {
        income_ref: income_ref.to_f,
        total_spending: total.to_f,
        over: total.round(2) > income_ref.round(2),
        by_type: spending_by_type_detail(relation, ids, planned),
        planned_total: planned_spending(planned, ids).round(2),
        planned_by_type: planned_by_type(planned, ids),
        planned: planned.map { |o| planned_entry(o) }
      },
      limits: period_limits(year, ref),
      savings: period_savings(year, month),
      spending_top: period_spending_top(year, month, today),
      income_by_user: income_by_user(year)
    }
  end

  # Income operations (sign '+', income type) of a year grouped per user,
  # sorted by amount desc. Disabled income types still count historically.
  def self.income_by_user(year)
    income_type_ids = Type.where(income: true).select(:id)
    sums = where(sign: "+", year: year).where(type_id: income_type_ids)
                                       .joins(:user).group("users.id").sum(:amount)
    names = User.where(id: sums.keys).index_by(&:id)
    sums.map { |uid, amount| { user_id: uid, name: names[uid]&.name, amount: amount.to_f } }
        .sort_by { |row| -row[:amount] }
  end

  # Savings vs limits card: enabled master categories with a limit, spending
  # grouped by master type (operations are booked on leaf/synonym types).
  def self.period_savings(year, month)
    types = Type.all.index_by(&:id)
    period_ops = (month ? by_month(year, month) : where(year: year)).includes(:type)
    limit_of = ->(t) { month ? effective_monthly_limit(t, year, month) : yearly_limit(t, year) }
    limited = Type.where(disabled: false).select { |t| (t.master_type_id || t.id) == t.id }.filter_map do |t|
      l = limit_of.call(t)
      l&.positive? ? { id: t.id, name: t.name, limit: l.round(2) } : nil
    end
    spent_by_master = Hash.new(0.0)
    period_ops.each do |o|
      spent_by_master[types[o.type_id]&.master_type_id || o.type_id] += signed_amount(o)
    end
    rows_all = limited.map do |x|
      spent = spent_by_master[x[:id]].round(2)
      saved = (x[:limit] - spent).round(2)
      { type_id: x[:id], name: x[:name], limit: x[:limit], spent: spent, saved: saved, pct: (saved / x[:limit] * 100).round(2) }
    end
    saved_rows = rows_all.select { |r| r[:saved].positive? }.sort_by { |r| [-r[:saved], r[:name]] }
    rows = saved_rows.first(5)
    rest = saved_rows.drop(5)
    altro = nil
    if rest.any?
      altro = {
        type_id: -1, name: "Altro",
        limit: rest.sum { |r| r[:limit] }.round(2),
        spent: rest.sum { |r| r[:spent] }.round(2),
        saved: rest.sum { |r| r[:saved] }.round(2),
        pct: (rest.sum { |r| r[:saved] } / rest.sum { |r| r[:limit] } * 100).round(2)
      }
    end
    total_limit = limited.sum { |x| x[:limit] }.round(2)
    total_spent = limited.sum { |x| spent_by_master[x[:id]] }.round(2)
    variance = (total_limit - total_spent).round(2)
    { rows: rows, altro: altro, total_limit: total_limit, total_spent: total_spent, variance: variance, over: variance.negative? }
  end

  def self.sum_expenses_by_type(ops)
    ops.select { |o| o.sign == "-" }.group_by(&:type_id).transform_values { |list| list.sum { |o| o.amount.to_f } }
  end

  def self.spending_top_entry(type, total, year_avg, ref_date, _year, base)
    roof_val = effective_monthly_limit(type, ref_date.year, ref_date.month)
    roof_val = nil if roof_val.present? && roof_val.negative?
    entry_at = limit_entries(type).select { |x| x[:year] < ref_date.year || (x[:year] == ref_date.year && x[:month] <= ref_date.month) }
                                  .max_by { |x| [x[:year], x[:month]] }
    roof_from = entry_at ? format("%04d-%02d", entry_at[:year], entry_at[:month]) : nil
    over = !base.nil? && total > base
    {
      type_id: type.id,
      type_name: type.name,
      total: total.round(2),
      year_avg: year_avg.round(2),
      roof: roof_val&.round(2),
      base: base&.round(2),
      over_amount: over ? (total - base).round(2) : nil,
      over_pct: over && base.positive? ? ((total - base) / base * 100).round(2) : nil,
      roof_from: roof_from,
      disabled: type.disabled == true
    }
  end

  def self.top_lists(entries, limit = 5)
    top_absolute = entries.sort_by { |e| -e[:total] }.first(limit)
    over = entries.select { |e| e[:over_amount] }
    near = entries.select { |e| !e[:over_amount] && e[:base] && e[:base].positive? && e[:total].positive? }
                  .sort_by { |e| e[:base] - e[:total] }
    top_over_amount = (over.sort_by { |e| -e[:over_amount] } + near).first(limit)
    top_over_pct = (over.sort_by { |e| -(e[:over_pct] || 0) } + near.sort_by { |e| -(e[:total] / e[:base]) }).first(limit)
    { top_absolute: top_absolute, top_over_amount: top_over_amount, top_over_pct: top_over_pct }
  end

  # Top spending per category for the month and the year cards
  def self.period_spending_top(year, month, today)
    ref_date = month ? Date.new(year, month, -1) : Date.new(year, today.month, today.day)
    year_ops = where(year: year).includes(:type).to_a
    year_groups = sum_expenses_by_type(year_ops)
    types_by_id = Type.all.index_by(&:id)

    year_entries = year_groups.map do |type_id, total|
      type = types_by_id[type_id]
      base = yearly_limit(type, year)
      spending_top_entry(type, total, total, ref_date, year, base)
    end

    month_entries = nil
    if month
      month_ops = year_ops.select { |o| o.month == month }
      month_groups = sum_expenses_by_type(month_ops)
      month_entries = month_groups.map do |type_id, total|
        type = types_by_id[type_id]
        base = effective_monthly_limit(type, ref_date.year, ref_date.month)
        base = nil if base.present? && base.negative?
        spending_top_entry(type, total, (year_groups[type_id] || 0) / 12.0, ref_date, year, base)
      end
    end

    year_top = top_lists(year_entries)
    {
      month: month_entries ? top_lists(month_entries) : nil,
      year: year_top,
      year_with_roof: year_top[:top_absolute].select { |e| e[:roof] }.first(5),
      year_no_roof: year_entries.select { |e| e[:roof].nil? && !e[:disabled] }.sort_by { |e| -e[:total] }.first(5)
    }
  end

  MONTH_LABELS = %w[Gen Feb Mar Apr Mag Giu Lug Ago Set Ott Nov Dic].freeze
  CHART_COLORS = ["#FF6384", "#36A2EB", "#FFCE56", "#4BC0C0", "#9966FF", "#FF9F40", "#C9CBCF", "#7BC8A4", "#E7E9ED", "#FDB45C"].freeze

  # Aggregated chart data for the given years (per year, per month, per day averages).
  # When month is given (single year), per_day holds the total per calendar day of that month.
  def self.chart_data(years, type_ids: [], month: nil, today: Date.current)
    scope = where(year: years)
    scope = scope.where(type_id: type_ids) if type_ids.any?
    ops = scope.includes(:type).order(:date).to_a
    by_sign = ops.group_by(&:sign)

    per_year = {
      labels: ops.map(&:year).uniq.sort.map(&:to_s),
      datasets: by_sign.sort.map do |sign, sign_ops|
        label = sign == "-" ? "Uscite" : "Entrate"
        by_year = sign_ops.group_by(&:year)
        { label: label, data: ops.map(&:year).uniq.sort.map do |y|
          (by_year[y] || []).sum do |o|
            o.amount.to_f
          end.round(2)
        end, background_color: sign == "-" ? "#FF6384" : "#36A2EB" }
      end
    }

    per_day_by_sign = by_sign.sort.map do |sign, sign_ops|
      cat = sign == "-" ? "Uscite" : "Entrate"
      by_type = sign_ops.group_by { |o| o.type.name }
      entries = by_type.sort.map do |type_name, type_ops|
        min_year = type_ops.map(&:year).min
        max_date = type_ops.map(&:date).max
        tot_days = (max_date - Date.new(min_year, 1, 1)).to_i + 1
        total = type_ops.sum { |o| o.amount.to_f }
        [type_name, (total / tot_days).round(2)]
      end
      {
        cat: cat,
        data: {
          labels: entries.map(&:first),
          datasets: [{ label: cat, data: entries.map(&:last), background_color: CHART_COLORS.first(entries.size) }]
        }
      }
    end

    per_month_by_sign = by_sign.sort.map do |sign, sign_ops|
      cat = sign == "-" ? "Uscite" : "Entrate"
      by_type = sign_ops.group_by { |o| o.type.name }
      year_map = Hash.new { |h, k| h[k] = [] }
      by_type.sort.each_with_index do |(type_name, type_ops), i|
        color = CHART_COLORS[i % CHART_COLORS.size]
        type_ops.group_by(&:year).each do |year, y_ops|
          monthly = Array.new(12, 0.0)
          y_ops.each { |o| monthly[o.month - 1] += o.amount.to_f }
          year_map[year] << { label: type_name, data: monthly.map { |v| v.round(2) }, background_color: color }
        end
      end
      {
        cat: cat,
        by_year: year_map.sort.map { |year, datasets| { year: year.to_s, data: { labels: MONTH_LABELS, datasets: datasets } } }
      }
    end

    per_day = nil
    if month && years.size == 1 && month.between?(1, 12)
      days_in_month = Date.new(years.first, month, 1).end_of_month.day
      per_day = {
        labels: (1..days_in_month).map(&:to_s),
        datasets: by_sign.sort.map do |sign, sign_ops|
          cat = sign == "-" ? "Uscite" : "Entrate"
          daily = Array.new(days_in_month, 0.0)
          sign_ops.each { |o| daily[o.day - 1] += o.amount.to_f if o.month == month }
          { label: cat, data: daily.map { |v| v.round(2) }, background_color: sign == "-" ? "#FF6384" : "#36A2EB" }
        end
      }
    end

    today_key = today.year * 10_000 + today.month * 100 + today.day
    saldo_today = ops.select { |o| o.year * 10_000 + o.month * 100 + o.day < today_key }
                     .sum { |o| o.sign == "+" ? o.amount.to_f : -o.amount.to_f }.round(2)

    { per_year: per_year, per_day_by_sign: per_day_by_sign, per_month_by_sign: per_month_by_sign, per_day: per_day, saldo_today: saldo_today }
  end

  # Form warnings: effective limit and month/year totals for a would-be operation
  def self.spending_limit_status(type:, date:, amount:, sign:, exclude_id: nil)
    year = date.year
    month = date.month
    month_ops = by_month(year, month).where(type_id: type.id, sign: "-")
    year_ops = where(year: year, type_id: type.id, sign: "-")
    month_ops = month_ops.where.not(id: exclude_id) if exclude_id
    year_ops = year_ops.where.not(id: exclude_id) if exclude_id
    total_month = (month_ops.sum(:amount) + amount).to_f.round(2)
    total_year = (year_ops.sum(:amount) + amount).to_f
    max_month = [year_ops.maximum(:month) || month, month].max
    avg_month = (total_year / max_month).round(2)
    entry_at = limit_entries(type).select { |x| x[:year] < year || (x[:year] == year && x[:month] <= month) }
                                  .max_by { |x| [x[:year], x[:month]] }
    limit = entry_at ? { amount: entry_at[:amount].round(2), from: format("%04d-%02d", entry_at[:year], entry_at[:month]) } : nil
    roof = type.spending_roof&.to_f
    cap = nil
    if sign == "-"
      if limit
        cap = limit[:amount] < total_month ? 1 : nil
      elsif roof && roof < total_month
        cap = 0
      end
    end
    { cap: cap, total_month: total_month, avg_month: avg_month, limit: limit, roof: roof&.round(2) }
  end

  # Limits over all active types (disabled never count), even without
  # spending in the period (e.g. planning a future year).
  def self.period_limits(year, income_ref)
    by_type = Type.where(disabled: false).filter_map do |t|
      avg = monthly_limit_avg_for_year(t, year)
      avg.positive? ? { type_id: t.id, name: t.name, amount: avg.to_f } : nil
    end.sort_by { |row| -row[:amount] }
    total = by_type.sum(0.0) { |row| row[:amount] }.round(2)
    {
      year: year,
      income_ref: income_ref.to_f,
      total_limit: total,
      over: total > income_ref,
      by_type: by_type
    }
  end

  # Derived (not saved) 12-month forecast on both sides: explicit recurrence
  # occurrences plus the trailing-12m average per type — expenses (debits of
  # spending types) and income (credits of pure-credit types). Masters with an
  # active rule are projected via the rule and excluded from the historical
  # average, so nothing is double counted. Per-month balance = income - total.
  def self.forecast_12m(today = Date.current)
    spending_ids = spending_type_ids
    avg_income = avg_monthly_income_12m(today, spending_ids)

    cy = today.year
    cm = today.month
    has_income_this_month = where(sign: "+").where.not(type_id: spending_ids)
                                            .where(year: cy, month: cm).exists?
    end_year, end_month = if has_income_this_month
                            [cy, cm]
                          else
                            (cm == 1 ? [cy - 1, 12] : [cy, cm - 1])
                          end
    end_idx = end_year * 12 + end_month
    start_idx = end_idx - 11

    master_ids = RecurrenceRule.where(active: true).pluck(:operation_id)
    # masters with an active rule and their realized occurrences are projected
    # via the rule, so they are excluded from the historical average
    window = where("year * 12 + month BETWEEN ? AND ?", start_idx, end_idx)
             .where.not(id: master_ids)
             .where("source_operation_id IS NULL OR source_operation_id NOT IN (?)", master_ids)
    avg_spending_by_type = window.where(sign: "-").where(type_id: spending_ids)
                                 .group(:type_id).sum(:amount)
                                 .transform_values { |v| v / 12.0 }
    avg_income_by_type = window.where(sign: "+").where.not(type_id: spending_ids)
                               .group(:type_id).sum(:amount)
                               .transform_values { |v| v / 12.0 }

    from = Date.new(cy, cm, 1)
    to = (from >> 11).end_of_month
    planned = planned_occurrences(from_date: from, to_date: to, include_realized: true)
    # the master's own date is the first occurrence (i=0): the rule only
    # generates the following ones, so count the master itself as a recurrence
    # when its date falls inside the forecast window (it is excluded from the
    # historical average, so without this it would be missing entirely)
    masters_in_window = where(id: master_ids).where(date: from..to).includes(:recurrence_rule).to_a
                                             .reject { |m| Repeatable.parse_date_list(m.recurrence_rule&.rule&.fetch("suppressed", nil)).include?(m.date) }
    planned_spending = planned_of_kind(planned + masters_in_window, spending_ids, :spending)
    planned_income = planned_of_kind(planned + masters_in_window, spending_ids, :income)

    all_type_ids = (avg_spending_by_type.keys | planned.map(&:type_id)).uniq
    types = Type.where(id: all_type_ids).index_by(&:id)
    names = types.transform_values(&:name)
    # blend factor for the limit adjustment: 0 = full limit, 1 = keep the full
    # historical average; 0.5 halves the gap between the two
    blend = Rails.application.config.bilancio[:forecast_limit_blend] || 0.5

    months = (0..11).map do |k|
      first = from >> k
      recur = in_month(planned_spending, first)
              .group_by(&:type_id)
              .transform_values { |list| list.sum { |o| o.amount.to_f } }
      type_ids = (avg_spending_by_type.keys | recur.keys).uniq
      by_type = type_ids.map do |tid|
        avg = avg_spending_by_type[tid] || 0.0
        rec = recur[tid] || 0.0
        limit = effective_monthly_limit(types[tid], first.year, first.month)
        # when the historical average exceeds the monthly limit, assume the user
        # intends to cut spending toward the limit but not all the way: blend
        # limit and average instead of dropping the history entirely
        avg_adj = limit && avg > limit ? limit + blend * (avg - limit) : avg
        { type_id: tid, name: names[tid] || "Altro", amount: (avg_adj + rec).round(2), average: avg_adj.round(2), limit: limit&.round(2), recurrence: rec.round(2) }
      end.sort_by { |e| -e[:amount] }
      total = by_type.sum { |e| e[:amount] }
      rec_total = recur.values.sum
      inc_recur = in_month(planned_income, first).sum { |o| o.amount.to_f }
      inc_avg = avg_income_by_type.values.sum
      income = inc_recur + inc_avg
      {
        year: first.year,
        month: first.month,
        total: total.round(2),
        recurrences: rec_total.round(2),
        averages: (total - rec_total).round(2),
        by_type: by_type,
        income: income.round(2),
        income_recurrences: inc_recur.round(2),
        income_averages: inc_avg.round(2),
        balance: (income - total).round(2),
        over: total.round(2) > income.round(2)
      }
    end

    total_12m = months.sum { |m| m[:total] }
    income_12m = months.sum { |m| m[:income] }
    {
      today: today.iso8601,
      avg_monthly_income_12m: avg_income.to_f,
      avg_monthly_income_forecast: (income_12m / 12.0).round(2),
      income_forecast_12m: income_12m.round(2),
      months: months,
      total_forecast_12m: total_12m.round(2),
      avg_monthly_forecast: (total_12m / 12.0).round(2),
      balance_12m: (income_12m - total_12m).round(2),
      over: total_12m.round(2) > income_12m.round(2)
    }
  end

  def self.spending_vs_income(today = Date.current)
    spending_type_ids = self.spending_type_ids
    avg_monthly_income = avg_monthly_income_12m(today, spending_type_ids)

    current_month = by_month(today.year, today.month)
    current_month_total = net_spending(current_month, spending_type_ids)

    month_start = Date.new(today.year, today.month, 1)
    month_planned = planned_occurrences(from_date: [today, month_start].max, to_date: month_start.end_of_month)

    cy_ops = where(year: today.year)
    cy_income = cy_ops.where(sign: "+").where.not(type_id: spending_type_ids).sum(:amount)
    cy_total = net_spending(cy_ops, spending_type_ids)

    {
      avg_monthly_income_12m: avg_monthly_income.to_f,
      current_month: {
        year: today.year,
        month: today.month,
        income_ref: avg_monthly_income.to_f,
        total_spending: current_month_total.to_f,
        over: current_month_total.round(2) > avg_monthly_income,
        by_type: spending_by_type(current_month, spending_type_ids),
        planned_total: planned_spending(month_planned, spending_type_ids).round(2),
        planned: month_planned.map { |o| planned_entry(o) }
      },
      current_year: {
        year: today.year,
        income: cy_income.to_f,
        total_spending: cy_total.to_f,
        over: cy_total.round(2) > cy_income.round(2),
        by_type: spending_by_type(cy_ops, spending_type_ids)
      },
      limits: limits_vs_income(today, avg_monthly_income),
      current_year_by_user: income_by_user(today.year)
    }
  end

  # Net spending: debits count positive, credits on spending categories negative.
  def self.net_spending(relation, spending_type_ids)
    relation.where(type_id: spending_type_ids)
            .sum("CASE WHEN operations.sign = '-' THEN operations.amount ELSE -operations.amount END")
  end

  def self.limits_vs_income(today, avg_monthly_income)
    # disabled types never count toward limits; all active types do,
    # even without spending in the year (e.g. planning a future year)
    by_type = Type.where("master_type_id = types.id").where(disabled: false).filter_map do |t|
      avg = monthly_limit_avg_for_year(t, today.year)
      avg.positive? ? { type_id: t.id, name: t.name, amount: avg.to_f } : nil
    end.sort_by { |row| -row[:amount] }
    total = by_type.sum(0.0) { |row| row[:amount] }.round(2)
    {
      year: today.year,
      income_ref: avg_monthly_income.to_f,
      total_limit: total,
      over: total > avg_monthly_income,
      by_type: by_type
    }
  end

  def self.limit_entries(type)
    raw = type.spending_limit
    raw_entries = if raw.is_a?(Array)
                    raw
                  else
                    (raw.is_a?(Hash) ? raw.values : [])
                  end
    raw_entries.filter_map do |e|
      next unless e.is_a?(Hash)

      y = e["year"] || e[:year]
      m = e["month"] || e[:month]
      a = e["amount"] || e[:amount]
      next unless y.is_a?(Numeric) && m.is_a?(Numeric) && a.is_a?(Numeric)
      next unless m.to_i.between?(1, 12) && y.to_i >= 2000

      { year: y.to_i, month: m.to_i, amount: a.to_f }
    end
  end

  # effective monthly limit at (year, month): latest dated entry valid from its
  # (year, month) onward, spending_roof as fallback
  def self.effective_monthly_limit(type, year, month)
    e = limit_entries(type).select { |x| x[:year] < year || (x[:year] == year && x[:month] <= month) }
                           .max_by { |x| [x[:year], x[:month]] }
    e ? e[:amount] : type.spending_roof&.to_f
  end

  def self.monthly_limit_avg_for_year(type, year)
    total = (1..12).sum { |m| effective_monthly_limit(type, year, m) || 0 }
    (total / 12).round(2)
  end

  # sum of the 12 effective monthly limits of the year, nil when no month has one
  def self.yearly_limit(type, year)
    vals = (1..12).map { |m| effective_monthly_limit(type, year, m) }
    vals.any? ? vals.compact.sum.round(2) : nil
  end

  # Same net spending as spending_by_type, but grouped per leaf type
  # (the year/month pages list single categories, not master types).
  # Virtual planned occurrences are merged in when present.
  def self.spending_by_type_detail(relation, spending_type_ids, planned = [])
    sums = relation.where(type_id: spending_type_ids).joins(:type)
                   .group("operations.type_id")
                   .sum("CASE WHEN operations.sign = '-' THEN operations.amount ELSE -operations.amount END")
    planned.each do |o|
      next unless spending_type_ids.include?(o.type_id)

      sums[o.type_id] = (sums[o.type_id] || 0) + signed_amount(o)
    end
    names = Type.where(id: sums.keys).index_by(&:id)
    sums.map { |type_id, amount| { type_id: type_id, name: names[type_id]&.name || "Altro", amount: amount.to_f } }
        .sort_by { |row| -row[:amount] }
  end

  def self.spending_by_type(relation, spending_type_ids)
    sums = relation.where(type_id: spending_type_ids).joins(:type)
                   .group("types.master_type_id")
                   .sum("CASE WHEN operations.sign = '-' THEN operations.amount ELSE -operations.amount END")
    names = Type.where(id: sums.keys).index_by(&:id)
    sums.map { |master_id, amount| { type_id: master_id, name: names[master_id]&.name || "Altro", amount: amount.to_f } }
        .sort_by { |row| -row[:amount] }
  end

  # A cash expense with no explicit withdrawals draws from the user's open
  # withdrawals FIFO (oldest first) until the amount is covered.
  def auto_link_cash_withdrawals_fifo
    return if cash_new_flow?
    return if sign != "-" || !account&.cash? || amount.blank? || withdrawal_ids.any?

    open_withdrawals = Withdrawal.where(user_id: user_id, complete: false, archive: false)
                                 .includes(:operations).order(:date, :id)
                                 .select { |w| w.remaining_amount.positive? }
    covered = 0.0
    selected = []
    open_withdrawals.each do |w|
      break if covered >= amount.to_f

      selected << w.id
      covered += w.remaining_amount.to_f
    end
    self.withdrawal_ids = selected
  end

  # A cash income on a cash account automatically becomes a withdrawal
  # linked back to the operation, so the money is tracked from the start.
  # Skipped when the income is linked to an existing withdrawal instead.
  def create_auto_withdrawal_for_cash_income
    return if cash_new_flow?
    return unless sign == "+" && account&.cash?
    return if withdrawal_ids.any?

    withdrawal = Withdrawal.create!(user: user, amount: amount, date: date, note: note, account: account, auto: true)
    operation_withdrawals.create!(withdrawal: withdrawal)
  end

  def collect_auto_withdrawal_ids
    @auto_withdrawal_ids = withdrawals.where(auto: true).ids
  end

  # Once the join rows are gone, an auto withdrawal with no operations left is removed.
  def destroy_orphaned_auto_withdrawals
    Withdrawal.where(id: @auto_withdrawal_ids).find_each do |w|
      w.destroy if w.auto? && !OperationWithdrawal.exists?(withdrawal_id: w.id)
    end
  end

  before_save do
    self.year = date.year
    self.month = date.month
    self.day = date.day
  end
end
