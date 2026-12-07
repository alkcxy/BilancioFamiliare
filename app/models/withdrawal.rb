# == Schema Information
#
# Table name: withdrawals
#
#  id         :integer          not null, primary key
#  amount     :decimal(12, 2)   not null
#  date       :date             not null
#  note       :string
#  year       :integer          not null
#  month      :integer          not null
#  day        :integer          not null
#  user_id    :integer          not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#

class Withdrawal < ApplicationRecord
  belongs_to :user, touch: true
  belongs_to :account, optional: true
  has_many :operation_withdrawals, dependent: :destroy
  has_many :operations, through: :operation_withdrawals

  validates :note, length: { maximum: 4000 }, presence: false
  validates :amount, presence: true
  validates :user_id, presence: true
  validates :date, presence: true

  # the archive list filters on archive AND complete: never archive without completing
  before_validation do
    self.complete = true if archive?
  end

  # Amount still spendable: withdrawal amount minus linked expenses.
  # Pass except: to skip an already-linked operation (e.g. on update).
  # Uses the loaded association when available to avoid N+1 queries.
  def remaining_amount(except: nil)
    ops = operations.to_a.select { |o| o.sign == '-' }
    ops = ops.reject { |o| o.id == except.id } if except&.persisted?
    amount - ops.sum(&:amount)
  end

  # A withdrawal is complete when all its cash is bound to operations,
  # even without the manual flag. Never unsets the flag automatically.
  def sync_complete_flag!
    update!(complete: true) if !complete? && remaining_amount <= 0
  end

  # Open withdrawals matching the given amount that are not yet linked to any
  # income operation (except_operation_id is excluded, for edit mode).
  def self.income_candidates(user_id:, amount:, except_operation_id: nil)
    linked_income_ids = OperationWithdrawal.joins(:operation)
      .where(operations: { sign: '+' })
      .where.not(operation_id: except_operation_id || 0)
      .select(:withdrawal_id)
    where(user_id: user_id, amount: amount, complete: false, archive: false)
      .where.not(id: linked_income_ids)
      .includes(:account)
      .order(date: :desc)
  end

  before_save do
     self.year = date.year
     self.month = date.month
     self.day = date.day
   end
end
