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
  belongs_to :account, optional: true
  has_many :operation_withdrawals, dependent: :destroy
  has_many :withdrawals, through: :operation_withdrawals

  # Keep the jbuilder caches fresh when the operation itself changes: the
  # linked withdrawals (their JSON embeds remaining) and the other operations
  # linked to the same withdrawals (their JSON embeds the withdrawals' remaining)
  after_save :touch_withdrawals_and_siblings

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

  validate :type_must_be_enabled
  validate :withdrawals_must_be_spendable

  def type_must_be_enabled
    if will_save_change_to_type_id? && type && type.disabled == true
      errors.add(:type_id, "categoria disattivata")
    end
  end

  # Only expenses can draw from a withdrawal. Each selected withdrawal must
  # exist, belong to the same user and not be complete, and the sum of their
  # remaining amounts must cover the operation amount. The rows are locked
  # (ordered by id to avoid deadlocks) for the whole save transaction, so two
  # concurrent operations cannot both spend the same remaining amount.
  # except: self on update avoids counting the existing links twice.
  def withdrawals_must_be_spendable
    if withdrawal_ids.present? && sign != '-'
      errors.add(:withdrawal_ids, 'collegabili solo a operazioni di spesa')
      return
    end
    return if withdrawal_ids.blank?
    ids = withdrawal_ids.uniq
    selected = Withdrawal.where(id: ids).lock.order(:id).to_a
    if selected.size != ids.size
      errors.add(:withdrawal_ids, 'prelievo non trovato')
      return
    end
    selected.each do |w|
      if w.user_id != user_id
        errors.add(:withdrawal_ids, "prelievo di un altro utente")
        next
      end
      # existing links may stay even if the withdrawal became complete in the meantime
      already_linked = persisted? && OperationWithdrawal.exists?(operation_id: id, withdrawal_id: w.id)
      if w.complete? && !already_linked
        errors.add(:withdrawal_ids, "prelievo completo")
      end
    end
    return if errors[:withdrawal_ids].any?
    remaining = selected.sum { |w| w.remaining_amount(except: self).to_f }
    if remaining < amount.to_f
      errors.add(:withdrawal_ids, "i prelievi selezionati non coprono l'importo")
    end
  end

  scope :by_month_and_sign, lambda { |year, month, sign| by_month(year, month).joins(:type, :user).where(sign: sign).order("types.name ASC, users.name ASC, operations.day ASC") }

  scope :by_month, lambda { |year, month| where(year: year, month: month) }

  scope :tot_operations_per_type_per_year, lambda { | year| select("*, sum(amount) sum_amount, master_types_types.name types_name").joins(:type).merge(Type.joins(:master_type)).order("master_types_types.name ASC").group("master_types_types.id").where(year: year) }

  def self.maximum_update(year)
    if year.blank?
      Operation.maximum(:updated_at)
    else
      Operation.where(year: year).maximum(:updated_at)
    end
  end

  # A type with at least one debit is a spending category: its credits are
  # reimbursements/refunds, not income. Only pure-credit types count as income.
  # Inactive types still count historically — they are only blocked for new operations.
  def self.spending_type_ids
    Type.joins(:operations).where(operations: { sign: '-' }).distinct.pluck(:id)
  end

  # Trailing 12 months: the window ends in the current month when it already
  # has income booked, otherwise in the previous month (a partial month
  # without income would lower the average).
  def self.avg_monthly_income_12m(today, spending_type_ids)
    cy, cm = today.year, today.month
    has_income_this_month = where(sign: '+').where.not(type_id: spending_type_ids)
                                             .where(year: cy, month: cm).exists?
    end_year, end_month = has_income_this_month ? [cy, cm] : (cm == 1 ? [cy - 1, 12] : [cy, cm - 1])
    end_idx = end_year * 12 + end_month
    income_12m = where(sign: '+').where.not(type_id: spending_type_ids)
                         .where('year * 12 + month BETWEEN ? AND ?', end_idx - 11, end_idx).sum(:amount)
    (income_12m / 12.0).round(2)
  end

  # Consolidated years use the average over the 12 months of that year;
  # current and future years use the trailing 12 months.
  def self.year_income_ref(year, today, spending_type_ids)
    if year < today.year
      income = where(year: year, sign: '+').where.not(type_id: spending_type_ids).sum(:amount)
      (income / 12.0).round(2)
    else
      avg_monthly_income_12m(today, spending_type_ids)
    end
  end

  # Ready-to-render card data for the year/month pages. A month summary
  # compares the month against the income reference of its year; a year
  # summary compares the year against the total income of that year.
  def self.period_summary(year:, month: nil, today: Date.current)
    year = year.to_i
    month = month.to_i if month
    ids = spending_type_ids
    ref = year_income_ref(year, today, ids)
    if month
      relation = by_month(year, month)
      income_ref = ref
    else
      relation = where(year: year)
      income_ref = where(year: year, sign: '+').where.not(type_id: ids).sum(:amount)
    end
    total = net_spending(relation, ids)
    {
      year: year,
      month: month,
      consolidated: year < today.year,
      spending: {
        income_ref: income_ref.to_f,
        total_spending: total.to_f,
        over: total.round(2) > income_ref.round(2),
        by_type: spending_by_type_detail(relation, ids),
      },
      limits: period_limits(year, ref),
    }
  end

  # Limits over all active types (disabled never count), even without
  # spending in the period (e.g. planning a future year).
  def self.period_limits(year, income_ref)
    by_type = Type.where(disabled: false).filter_map do |t|
      avg = monthly_limit_avg_for_year(t, year)
      avg > 0 ? { type_id: t.id, name: t.name, amount: avg.to_f } : nil
    end.sort_by { |row| -row[:amount] }
    total = by_type.sum(0.0) { |row| row[:amount] }.round(2)
    {
      year: year,
      income_ref: income_ref.to_f,
      total_limit: total,
      over: total > income_ref,
      by_type: by_type,
    }
  end

  def self.spending_vs_income(today = Date.current)
    spending_type_ids = self.spending_type_ids
    avg_monthly_income = avg_monthly_income_12m(today, spending_type_ids)

    current_month = by_month(today.year, today.month)
    current_month_total = net_spending(current_month, spending_type_ids)

    cy_ops = where(year: today.year)
    cy_income = cy_ops.where(sign: '+').where.not(type_id: spending_type_ids).sum(:amount)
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
      },
      current_year: {
        year: today.year,
        income: cy_income.to_f,
        total_spending: cy_total.to_f,
        over: cy_total.round(2) > cy_income.round(2),
        by_type: spending_by_type(cy_ops, spending_type_ids),
      },
      limits: limits_vs_income(today, avg_monthly_income),
      current_year_by_user: begin
        salary_type_ids = Type.where(income: true).select(:id)
        sums = where(sign: '+', year: today.year).where(type_id: salary_type_ids)
                  .joins(:user).group('users.id').sum(:amount)
        names = User.where(id: sums.keys).index_by(&:id)
        sums.map { |uid, amount| { user_id: uid, name: names[uid]&.name, amount: amount.to_f } }
            .sort_by { |row| -row[:amount] }
      end,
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
    by_type = Type.where('master_type_id = types.id').where(disabled: false).filter_map do |t|
      avg = monthly_limit_avg_for_year(t, today.year)
      avg > 0 ? { type_id: t.id, name: t.name, amount: avg.to_f } : nil
    end.sort_by { |row| -row[:amount] }
    total = by_type.sum(0.0) { |row| row[:amount] }.round(2)
    {
      year: today.year,
      income_ref: avg_monthly_income.to_f,
      total_limit: total,
      over: total > avg_monthly_income,
      by_type: by_type,
    }
  end

  def self.monthly_limit_avg_for_year(type, year)
    raw = type.spending_limit
    raw_entries = raw.is_a?(Array) ? raw : (raw.is_a?(Hash) ? raw.values : [])
    entries = raw_entries.filter_map do |e|
      next unless e.is_a?(Hash)
      y = e['year'] || e[:year]
      m = e['month'] || e[:month]
      a = e['amount'] || e[:amount]
      next unless y.is_a?(Numeric) && m.is_a?(Numeric) && a.is_a?(Numeric)
      next unless m.to_i.between?(1, 12) && y.to_i >= 2000
      { year: y.to_i, month: m.to_i, amount: a.to_f }
    end
    total = (1..12).sum do |m|
      e = entries.select { |x| x[:year] < year || (x[:year] == year && x[:month] <= m) }
                 .max_by { |x| [x[:year], x[:month]] }
      (e ? e[:amount] : type.spending_roof).to_f
    end
    (total / 12).round(2)
  end

  # Same net spending as spending_by_type, but grouped per leaf type
  # (the year/month pages list single categories, not master types).
  def self.spending_by_type_detail(relation, spending_type_ids)
    sums = relation.where(type_id: spending_type_ids).joins(:type)
                   .group('operations.type_id')
                   .sum("CASE WHEN operations.sign = '-' THEN operations.amount ELSE -operations.amount END")
    names = Type.where(id: sums.keys).index_by(&:id)
    sums.map { |type_id, amount| { type_id: type_id, name: names[type_id]&.name || 'Altro', amount: amount.to_f } }
        .sort_by { |row| -row[:amount] }
  end

  def self.spending_by_type(relation, spending_type_ids)
    sums = relation.where(type_id: spending_type_ids).joins(:type)
                   .group('types.master_type_id')
                   .sum("CASE WHEN operations.sign = '-' THEN operations.amount ELSE -operations.amount END")
    names = Type.where(id: sums.keys).index_by(&:id)
    sums.map { |master_id, amount| { type_id: master_id, name: names[master_id]&.name || 'Altro', amount: amount.to_f } }
      .sort_by { |row| -row[:amount] }
  end

  before_save do
     self.year = date.year
     self.month = date.month
     self.day = date.day
   end
end
