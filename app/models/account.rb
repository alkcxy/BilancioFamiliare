# A bank account, card, cash wallet or broker account. Identified by IBAN.
# kind drives behavior: 'cash' is the Contanti wallet, 'investment' a broker.
# opening_balance/opening_date define the tracked perimeter start: movements
# before opening_date are absorbed in the opening balance, not tracked per account.
class Account < ApplicationRecord
  KINDS = %w[bank cash investment].freeze

  has_many :operations, dependent: :nullify
  has_many :withdrawals, dependent: :nullify
  has_many :transfers_from, class_name: 'Transfer', foreign_key: :from_account_id, dependent: :nullify
  has_many :transfers_to, class_name: 'Transfer', foreign_key: :to_account_id, dependent: :nullify
  belongs_to :user, optional: true

  validates :name, presence: true, length: { maximum: 70 }, uniqueness: { case_sensitive: false }
  validates :description, length: { maximum: 4000 }, presence: false
  validates :kind, inclusion: { in: KINDS }
  validates :opening_balance, numericality: true
  validates :opening_date, presence: true

  def cash?
    kind == 'cash'
  end

  # Balance as of a date: opening (when reached) + operations on this account
  # + transfers in - transfers out, all within [opening_date, as_of].
  # Transfers are excluded from income/spending totals by design.
  def balance(as_of = Date.current, except_transfer_id: nil)
    return opening_balance.to_f if as_of < opening_date
    ops = Operation.where(account_id: id).where('date >= ? AND date <= ?', opening_date, as_of)
    ops_sum = ops.sum("CASE WHEN operations.sign = '+' THEN operations.amount ELSE -operations.amount END").to_f
    tin = Transfer.where(to_account_id: id).where('date >= ? AND date <= ?', opening_date, as_of)
    tout = Transfer.where(from_account_id: id).where('date >= ? AND date <= ?', opening_date, as_of)
    tin = tin.where.not(id: except_transfer_id) if except_transfer_id
    tout = tout.where.not(id: except_transfer_id) if except_transfer_id
    opening_balance.to_f + ops_sum + tin.sum(:amount).to_f - tout.sum(:amount).to_f
  end
end
