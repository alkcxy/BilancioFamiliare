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

  validates :amount, presence: true, numericality: { greater_than: 0 }
  validates :date, presence: true
  validates :user_id, presence: true
  validates :note, presence: { message: "obbligatoria" }
  validate :at_least_one_account
  validate :accounts_must_differ
  validate :from_account_balance_stays_non_negative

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
end
