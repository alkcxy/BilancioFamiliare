class Movement < ApplicationRecord
  include Repeatable
  include MovementStatistics

  scope :by_month, ->(year, month) { where(year: year, month: month) }
  # User-facing facades: operations keep a category and at most one side,
  # transfers have both sides or no category (one-side rows are adjustments).
  scope :operations, -> { where.not(type_id: nil).where("from_account_id IS NULL OR to_account_id IS NULL") }
  scope :transfers, -> { where("from_account_id IS NOT NULL AND to_account_id IS NOT NULL").or(where(type_id: nil)) }
  # Direction filter on the facade sign: debits exit from an account (or are
  # orphans with stored "-"), credits enter one (or orphans with stored "+").
  # Meant for the operations facade, where at most one side is present.
  scope :with_sign, lambda { |sign|
    if sign == "-"
      where("from_account_id IS NOT NULL OR (to_account_id IS NULL AND sign = '-')")
    else
      where("to_account_id IS NOT NULL OR (from_account_id IS NULL AND sign = '+')")
    end
  }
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
  validates :note, length: { maximum: 4000 }, presence: false
  validate :at_least_one_side_or_category
  validate :accounts_must_differ
  validate :from_account_balance_stays_non_negative
  validate :accounts_open_at_movement_date
  validate :sign_consistency
  validate :type_must_be_enabled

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
  # Both-sides rows (transfers) have no operation sign.
  def sign
    return self[:sign] if self[:sign].present?
    return nil if transfer?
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

  # Legacy-facing aliases: the operations facade, the views and the recurrence
  # code keep the old names until the legacy tables are dropped.
  def source_operation_id
    source_movement_id
  end

  def source_operation
    source_movement
  end

  def realized_operations
    realized_movements
  end

  # Virtual attributes for the adjustment-by-target form of the transfers
  # facade: when target_balance is set, amount and sides are derived from the
  # account balance on the movement date.
  attr_accessor :target_balance, :target_account_id

  before_validation :derive_from_target_balance, if: -> { target_balance.present? }

  # Maps an operation-form sign + account onto the movement sides: "-" exits
  # from the account, "+" enters it, a nil account is an orphan that keeps the
  # stored sign. Single source of truth for the operations facade, the API
  # input and the MCP tools. Returns [from_account_id, to_account_id, sign].
  def self.sides_for(sign, account_id)
    return [nil, nil, sign] if account_id.nil?
    return [nil, account_id, nil] if sign == "+"

    [account_id, nil, nil]
  end

  # Builds the realized occurrence of a recurring master at a date, copying
  # every propagated attribute. Used by materialize_due! and by realize. The
  # amount defaults to the master's; callers with the rule at hand pass its
  # effective amount so a rule override applies to the new occurrence only.
  def self.build_occurrence(master, date, amount: nil)
    occurrence = new(
      note: master.note, raw_note: master.raw_note, amount: amount || master.amount,
      type_id: master.type_id, user_id: master.user_id,
      from_account_id: master.from_account_id, to_account_id: master.to_account_id,
      sign: master.orphan? ? master[:sign] : nil,
      date: date, source_movement_id: master.id
    )
    # Reuse the master's loaded accounts so planned occurrences do not
    # lazy-load them one by one when serialized.
    occurrence.from_account = master.from_account if master.association(:from_account).loaded?
    occurrence.to_account = master.to_account if master.association(:to_account).loaded?
    occurrence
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

  # Cash direction: income, cost, invested, disinvested, internal. Ruby source of
  # the SIGNED_AMOUNT_SQL signs: the null side decides first (from null is
  # income, to null is cost), then the investment perimeter between own accounts.
  def self.direction_of(m)
    return m[:sign] == "-" ? "cost" : "income" if m.orphan?
    return "income" if m.from_account_id.nil?
    return "cost" if m.to_account_id.nil?
    return "internal" if m.from_account&.kind == "investment" && m.to_account&.kind == "investment"
    return "disinvested" if m.from_account&.kind == "investment"
    return "invested" if m.to_account&.kind == "investment"

    "internal"
  end

  def direction
    self.class.direction_of(self)
  end

  # Sign of a direction for statistics: money leaving the spendable perimeter
  # is positive, money entering it negative, internal flows zero.
  def self.signed_value(direction, amount)
    case direction
    when "cost", "invested" then amount.to_f
    when "income", "disinvested" then -amount.to_f
    else 0.0
    end
  end

  # Directions that increase spending against the limits: money leaving the
  # spendable perimeter, toward null or toward an investment account.
  def self.spending_direction?(direction)
    %w[cost invested].include?(direction)
  end

  # Signed amount for statistics, derived from the direction via signed_value.
  def self.signed_amount(m)
    signed_value(direction_of(m), m.amount)
  end

  # A type with at least one cost-direction movement is a spending category:
  # its refunds are not income. Only pure-income types count as income.
  def self.spending_type_ids
    stats_scope.where("#{SIGNED_AMOUNT_SQL} > 0").distinct.pluck(:type_id)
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

        movement = build_occurrence(master, d, amount: rule.effective_amount)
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
        occ.amount = rule.effective_amount
        occ.date = d
        occ.year = d.year
        occ.month = d.month
        occ.day = d.day
        occ.planned = true
        occ.recurrence_master_id = master.id
        occ.recurrence_rule_id = rule.id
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

  # Account side JSON for the facade payloads and the jbuilder partials.
  def self.facade_account_json(account)
    account && { id: account.id, name: account.name, kind: account.kind }
  end

  # Recurrence group of this master: created occurrences (siblings), planned
  # occurrences and removed dates, in the same shape the detail pages emit.
  # Shared by the detail partial and the recurrences index so both render
  # identical data. except_movement_id excludes one realized occurrence from
  # the siblings (the child being viewed on its detail page).
  def recurrence_group(today: Date.current, except_movement_id: nil)
    rule = recurrence_rule
    realized = realized_movements.sort_by(&:date)
    realized_dates = realized.map(&:date).to_set
    suppressed = Repeatable.parse_date_list(rule&.rule&.[]("suppressed"))
    active = rule&.active?
    planned = if active
                Repeatable.occurrence_dates(rule.rule, start_date, today >> 12).filter_map do |d|
                  { date: d.iso8601, amount: rule.effective_amount.to_f, sign: sign } if d >= today && !realized_dates.include?(d) && !suppressed.include?(d)
                end
              else
                []
              end
    {
      master_id: id,
      master_date: date.iso8601,
      siblings: realized.reject { |m| m.id == except_movement_id }.map { |m| { id: m.id, date: m.date.iso8601, amount: m.amount.to_f, sign: m.sign } },
      planned: planned,
      suppressed: active ? suppressed.map(&:iso8601).sort : []
    }
  end

  # Operation-shaped JSON for the broadcast payloads and the API consumers:
  # the facade readers replace the side columns so the frontend store keeps
  # working on the legacy field names.
  def self.facade_json(movement, include_type: %i[id name spending_roof spending_limit])
    json = movement.as_json(include: { type: { only: include_type }, user: { only: %i[id name] } })
    json["sign"] = movement.sign
    json["account_id"] = movement.account_id
    json["account"] = movement.account && { id: movement.account.id, name: movement.account.name,
                                            iban: movement.account.iban, kind: movement.account.kind }
    json["from_account"] = facade_account_json(movement.from_account)
    json["to_account"] = facade_account_json(movement.to_account)
    json["source_operation_id"] = movement.source_movement_id
    json["signed_amount"] = signed_amount(movement)
    json["direction"] = movement.direction
    json
  end

  # ActionCable payload on the operations channel, same shape the frontend
  # store already consumes, with the facade readers for sign and account.
  # Only operation-kind rows are broadcast: transfer-kind rows keep their own
  # list, invalidated by the cache stamp.
  def self.broadcast_change(movement, method)
    return unless movement.operation?

    payload = facade_json(movement)
    ActionCable.server.broadcast "operations",
                                 { message: payload.merge("has_recurrence_rule" => movement.recurrence_rule.present?),
                                   method: method, max: movement.updated_at.to_i, year: movement.year }
  end

  private

  def type_must_be_enabled
    return unless will_save_change_to_type_id? && type && type.disabled == true

    errors.add(:type_id, "categoria disattivata")
  end

  MAX_TARGET = 9_999_999_999.99 # amount column is decimal(12,2)

  def derive_from_target_balance
    account = Account.find_by(id: target_account_id)
    if account.nil?
      errors.add(:account_id, "seleziona un conto valido")
      return
    end
    target = parse_target_balance
    return if target.nil? || date.nil?

    current = Movement.balance_for(account, date, except_movement_id: persisted? ? id : nil)
    delta = (target - current).round(2)
    if delta.zero?
      errors.add(:target_balance, "coincide con il saldo attuale del conto")
      return
    end
    if delta.abs > MAX_TARGET
      errors.add(:target_balance, "fuori scala per il campo importo")
      return
    end
    self.amount = delta.abs
    if delta.positive?
      self.to_account = account
      self.from_account = nil
    else
      self.from_account = account
      self.to_account = nil
    end
  end

  def parse_target_balance
    target = Float(target_balance)
    unless target.finite? && target.abs <= MAX_TARGET
      errors.add(:target_balance, "deve essere un numero valido")
      return nil
    end
    target
  rescue ArgumentError, TypeError
    errors.add(:target_balance, "deve essere un numero valido")
    nil
  end

  def at_least_one_side_or_category
    return if from_account_id.present? || to_account_id.present? || type_id.present? || self[:sign].present?

    errors.add(:base, "serve almeno un conto, una categoria o un segno")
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

  # Historical rows dated before the account opening stay updatable: the check
  # runs on create always, and on update only when the date or the sides change.
  def accounts_open_at_movement_date
    return if date.blank?
    return if persisted? && !will_save_change_to_date? && !will_save_change_to_from_account_id? && !will_save_change_to_to_account_id?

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
