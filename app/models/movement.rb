class Movement < ApplicationRecord
  include Repeatable
  set_start_date :date

  belongs_to :from_account, class_name: "Account", optional: true, touch: true
  belongs_to :to_account, class_name: "Account", optional: true, touch: true
  belongs_to :type, optional: true, touch: true
  belongs_to :user, touch: true
  belongs_to :source_movement, class_name: "Movement", optional: true, touch: true
  has_many :realized_movements, class_name: "Movement", foreign_key: :source_movement_id, dependent: :nullify

  validates :amount, presence: true, numericality: { greater_than: 0 }
  validates :date, presence: true
  validates :user_id, presence: true
  validate :at_least_one_side_or_category
  validate :accounts_must_differ
  validate :from_account_balance_stays_non_negative
  validate :accounts_open_at_movement_date, on: :create
  validate :sign_consistency

  before_save do
    self.year = date.year
    self.month = date.month
    self.day = date.day
  end

  def transfer?
    from_account_id.present? && to_account_id.present?
  end

  def operation?
    type_id.present? && !transfer?
  end

  def adjustment?
    type_id.nil? && !transfer?
  end

  def orphan?
    from_account_id.nil? && to_account_id.nil?
  end

  # Operation-compatible readers: the operations facade and the recurrence
  # code use them, so the legacy interface keeps working on movements.
  # sign comes from the stored column for orphans, otherwise from the sides.
  def sign
    return self[:sign] if self[:sign].present?
    return "-" if from_account_id.present?
    return "+" if to_account_id.present?

    nil
  end

  def account
    from_account || to_account
  end

  def account_id
    from_account_id || to_account_id
  end

  # Balance of an account at a date, computed from movements only.
  # Movements before the account opening date never count, and a date before
  # the opening date yields the opening balance itself.
  def self.balance_for(account, as_of, except_movement_id: nil)
    return account.opening_balance.to_f if as_of < account.opening_date

    scope = where("date >= ? AND date <= ?", account.opening_date, as_of)
    scope = scope.where.not(id: except_movement_id) if except_movement_id
    incoming = scope.where(to_account_id: account.id).sum(:amount).to_f
    outgoing = scope.where(from_account_id: account.id).sum(:amount).to_f
    account.opening_balance.to_f + incoming - outgoing
  end

  # [source_movement_id, date] pairs already realized as real movements
  def self.realized_occurrence_keys
    where.not(source_movement_id: nil).pluck(:source_movement_id, :date).map { |mid, d| [mid, d] }.to_set
  end

  # Signed amount for statistics: costs positive, refunds and income negative.
  # Direction is derived from the sides; orphans fall back to the stored sign.
  # Internal movements between spendable accounts never count.
  def self.signed_amount(m)
    return m[:sign] == "-" ? m.amount.to_f : -m.amount.to_f if m.orphan?
    return -m.amount.to_f if m.from_account_id.nil?
    return -m.amount.to_f if m.from_account&.kind == "investment"
    return m.amount.to_f if m.to_account_id.nil?
    return m.amount.to_f if m.to_account&.kind == "investment"

    0.0
  end

  # A type with at least one cost-direction movement is a spending category:
  # its refunds are not income. Only pure-income types count as income.
  def self.spending_type_ids
    ids = where(to_account_id: nil).distinct.pluck(:type_id) +
          joins(:to_account).where(accounts: { kind: "investment" }).distinct.pluck(:type_id) +
          where(from_account_id: nil, to_account_id: nil, sign: "-").distinct.pluck(:type_id)
    Type.where(id: ids.uniq.compact).pluck(:id)
  end

  # Turns every occurrence of an active rule whose date has passed (<= today)
  # into a real movement linked to its master, unless already realized.
  # Occurrences that fail validation are skipped, so this is safe on reads.
  def self.materialize_due!(today = Date.current)
    created = []
    rules = RecurrenceRule.where(active: true).includes(:movement).to_a
    return created if rules.empty?

    realized = realized_occurrence_keys
    rules.each do |rule|
      master = rule.movement
      next unless master

      Repeatable.occurrence_dates(rule.rule, master.start_date, today).each do |d|
        next if realized.include?([master.id, d])

        movement = new(
          note: master.note, raw_note: master.raw_note, amount: master.amount,
          type_id: master.type_id, user_id: master.user_id,
          from_account_id: master.from_account_id, to_account_id: master.to_account_id,
          sign: master.orphan? ? master[:sign] : nil,
          date: d, source_movement_id: master.id
        )
        begin
          if movement.save
            created << movement
            broadcast_change(movement, "create")
          end
        rescue ActiveRecord::RecordNotUnique
          next
        end
      end
    end
    created
  end

  # Virtual (unsaved) occurrences of all active rules between from_date and
  # to_date inclusive, flagged planned with recurrence_master_id.
  def self.planned_occurrences(from_date:, to_date:, include_realized: false)
    rules = RecurrenceRule.where(active: true).includes(:movement).to_a
    return [] if rules.empty?

    masters = where(id: rules.map(&:operation_id)).includes(:type, :user, :from_account, :to_account).index_by(&:id)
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
        occ.from_account = master.from_account
        occ.to_account = master.to_account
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

  def self.planned_entry(o)
    { id: nil, master_id: o.recurrence_master_id, planned: true, date: o.date.iso8601,
      year: o.year, month: o.month, day: o.day, amount: o.amount.to_f, sign: o.sign,
      type_id: o.type_id, note: o.note }
  end

  def self.planned_spending(ops, spending_type_ids)
    ops.select { |o| spending_type_ids.include?(o.type_id) }.sum { |o| signed_amount(o) }
  end

  def self.planned_by_type(ops, spending_type_ids)
    groups = ops.select { |o| spending_type_ids.include?(o.type_id) }
                .group_by(&:type_id)
                .transform_values { |list| list.sum { |o| signed_amount(o) } }
    names = Type.where(id: groups.keys).index_by(&:id)
    groups.map { |type_id, amount| { type_id: type_id, name: names[type_id]&.name || "Altro", amount: amount.round(2) } }
          .sort_by { |row| -row[:amount] }
  end

  # Planned occurrences of one side: spending (cost direction of spending
  # types) or income (negative direction of pure-income types)
  def self.planned_of_kind(ops, spending_ids, kind)
    ops.select do |o|
      if kind == :spending
        signed_amount(o).positive? && spending_ids.include?(o.type_id)
      else
        signed_amount(o).negative? && !spending_ids.include?(o.type_id)
      end
    end
  end

  # Movements whose date falls inside the month starting at month_start
  def self.in_month(ops, month_start)
    month_end = month_start.end_of_month
    ops.select { |o| o.date >= month_start && o.date <= month_end }
  end

  # True when the period is entirely in the future (planned occurrences apply)
  def self.future_period?(year, month, today = Date.current)
    month ? (year > today.year || (year == today.year && month > today.month)) : year > today.year
  end

  # ActionCable payload on the operations channel, same shape the frontend
  # store already consumes, with the facade readers for sign and account.
  def self.broadcast_change(movement, method)
    account = movement.account
    payload = movement.as_json(include: { type: { only: %i[id name spending_roof spending_limit] },
                                          user: { only: %i[id name] } })
    payload["sign"] = movement.sign
    payload["account_id"] = movement.account_id
    payload["account"] = account && { id: account.id, name: account.name, iban: account.iban, kind: account.kind }
    payload["source_operation_id"] = movement.source_movement_id
    ActionCable.server.broadcast "operations",
                                 { message: payload.merge("has_recurrence_rule" => movement.recurrence_rule.present?),
                                   method: method, max: movement.updated_at.to_i, year: movement.year }
  end

  private

  def at_least_one_side_or_category
    return if from_account_id.present? || to_account_id.present? || type_id.present?

    errors.add(:base, "serve almeno un conto o una categoria")
  end

  def accounts_must_differ
    return unless from_account_id.present? && from_account_id == to_account_id

    errors.add(:to_account_id, "non può essere uguale al conto di uscita")
  end

  def from_account_balance_stays_non_negative
    return if from_account.nil? || from_account.allow_negative? || amount.blank? || date.blank?
    return if date < from_account.opening_date

    projected = Movement.balance_for(from_account, date, except_movement_id: persisted? ? id : nil) - amount.to_f
    errors.add(:from_account_id, "saldo del conto di uscita insufficiente") if projected.negative?
  end

  def accounts_open_at_movement_date
    return if date.blank?

    [from_account, to_account].compact.each do |account|
      next if account.opening_date.blank? || date >= account.opening_date

      errors.add(:base, "il conto #{account.name} non risulta aperto alla data del movimento")
    end
  end

  def sign_consistency
    stored = self[:sign]
    if orphan?
      errors.add(:sign, "obbligatorio per i movimenti senza conti") if stored.blank?
      errors.add(:sign, "valore non valido") if stored.present? && !%w[- +].include?(stored)
    elsif stored.present?
      errors.add(:sign, "non va impostato quando e presente un conto")
    end
  end
end
