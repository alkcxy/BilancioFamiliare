class Movement < ApplicationRecord
  belongs_to :from_account, class_name: "Account", optional: true, touch: true
  belongs_to :to_account, class_name: "Account", optional: true, touch: true
  belongs_to :type, optional: true, touch: true
  belongs_to :user, touch: true
  belongs_to :source_movement, class_name: "Movement", optional: true, touch: true
  has_many :realized_movements, class_name: "Movement", foreign_key: :source_movement_id, dependent: :nullify

  validates :amount, presence: true, numericality: { greater_than: 0 }
  validates :date, presence: true
  validates :user_id, presence: true
  validates :sign, inclusion: { in: %w[- +] }, allow_nil: true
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
    if from_account_id.nil? && to_account_id.nil?
      errors.add(:sign, "obbligatorio per i movimenti senza conti") if sign.blank?
    elsif sign.present?
      errors.add(:sign, "non va impostato quando e presente un conto")
    end
  end
end
