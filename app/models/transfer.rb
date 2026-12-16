# == Schema Information
#
# Table name: transfers
#
#  id              :bigint           not null, primary key
#  from_account_id :bigint
#  to_account_id   :bigint
#  amount          :decimal(12, 2)   not null
#  date            :date             not null
#  year            :integer          not null
#  month           :integer          not null
#  day             :integer          not null
#  user_id         :bigint           not null
#  note            :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#

# Movement of money between two own accounts (giroconto, versamento/prelievo
# su broker, prelievo bancomat banca -> contanti). When one side is null it is
# an adjustment: money entering/leaving the tracked perimeter. A note is always
# required so every movement is explained. Transfers are never income or
# spending: summaries ignore this table.
class Transfer < ApplicationRecord
  belongs_to :from_account, class_name: "Account", optional: true, touch: true
  belongs_to :to_account, class_name: "Account", optional: true, touch: true
  belongs_to :user, touch: true

  # Virtual attributes for the adjustment-by-target form: when target_balance is
  # set, amount and side are derived from the account balance on the transfer date.
  attr_accessor :account_id, :target_balance

  validates :amount, presence: true, numericality: { greater_than: 0 }
  validates :date, presence: true
  validates :user_id, presence: true
  validates :note, presence: { message: "obbligatoria" }
  validate :at_least_one_account
  validate :accounts_must_differ
  validate :from_account_balance_stays_non_negative

  before_validation :derive_from_target_balance, if: -> { target_balance.present? }

  before_save do
    self.year = date.year
    self.month = date.month
    self.day = date.day
  end

  def adjustment?
    from_account_id.nil? || to_account_id.nil?
  end

  private

  def at_least_one_account
    errors.add(:base, "serve almeno un conto") if from_account_id.nil? && to_account_id.nil?
  end

  def accounts_must_differ
    return unless from_account_id.present? && from_account_id == to_account_id

    errors.add(:to_account_id, "non può essere uguale al conto di origine")
  end

  def from_account_balance_stays_non_negative
    return if from_account.nil? || from_account.allow_negative?

    projected = from_account.balance(date, except_transfer_id: persisted? ? id : nil) - amount.to_f
    errors.add(:from_account_id, "saldo del conto di origine insufficiente") if projected.negative?
  end

  MAX_TARGET = 9_999_999_999.99 # amount column is decimal(12,2)

  def derive_from_target_balance
    account = Account.find_by(id: account_id)
    if account.nil?
      errors.add(:account_id, "seleziona un conto valido")
      return
    end
    target = parse_target_balance
    return if target.nil? || date.nil?

    current = account.balance(date, except_transfer_id: persisted? ? id : nil)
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
end
