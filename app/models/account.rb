# A bank account, card, cash wallet or broker account. Identified by IBAN.
# kind drives behavior: 'cash' is the Contanti wallet, 'investment' a broker.
# opening_balance/opening_date define the tracked perimeter start: movements
# before opening_date are absorbed in the opening balance, not tracked per account.
class Account < ApplicationRecord
  KINDS = %w[bank cash investment].freeze

  has_many :operations, dependent: :nullify
  has_many :withdrawals, dependent: :nullify
  has_many :transfers_from, class_name: "Transfer", foreign_key: :from_account_id, dependent: :nullify
  has_many :transfers_to, class_name: "Transfer", foreign_key: :to_account_id, dependent: :nullify
  belongs_to :user, optional: true

  validates :name, presence: true, length: { maximum: 70 }, uniqueness: { case_sensitive: false }
  validates :description, length: { maximum: 4000 }, presence: false
  validates :kind, inclusion: { in: KINDS }
  validates :opening_balance, numericality: true
  validates :opening_date, presence: true

  def cash?
    kind == "cash"
  end

  # Last date the account was touched by an operation or a transfer
  # (drives the "stale value" hint on investment accounts)
  def last_activity_date
    self.class.last_activity_map[id]
  end

  # account_id => last activity date: opening_date is the baseline (the opening
  # balance itself is an update of the value), then operations and transfers
  # in both directions
  def self.last_activity_map
    opening = pluck(:id, :opening_date).to_h
    ops = Operation.where.not(account_id: nil).group(:account_id).maximum(:date)
    incoming = Transfer.group(:to_account_id).maximum(:date)
    outgoing = Transfer.group(:from_account_id).maximum(:date)
    opening.keys.to_h do |id|
      [id, [opening[id], ops[id], incoming[id], outgoing[id]].compact.max]
    end
  end

  # Balance as of a date: opening (when reached) + operations on this account
  # + transfers in - transfers out, all within [opening_date, as_of].
  # Transfers are excluded from income/spending totals by design.
  def balance(as_of = Date.current, except_transfer_id: nil)
    return opening_balance.to_f if as_of < opening_date

    ops = Operation.where(account_id: id).where("date >= ? AND date <= ?", opening_date, as_of)
    ops_sum = ops.sum("CASE WHEN operations.sign = '+' THEN operations.amount ELSE -operations.amount END").to_f
    tin = Transfer.where(to_account_id: id).where("date >= ? AND date <= ?", opening_date, as_of)
    tout = Transfer.where(from_account_id: id).where("date >= ? AND date <= ?", opening_date, as_of)
    tin = tin.where.not(id: except_transfer_id) if except_transfer_id
    tout = tout.where.not(id: except_transfer_id) if except_transfer_id
    opening_balance.to_f + ops_sum + tin.sum(:amount).to_f - tout.sum(:amount).to_f
  end
end
