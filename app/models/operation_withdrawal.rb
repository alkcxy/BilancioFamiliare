class OperationWithdrawal < ApplicationRecord
  belongs_to :operation, touch: true
  belongs_to :withdrawal, touch: true

  # Withdrawal ids already linked to an income operation ('+'), optionally
  # excluding one operation (self, in edit mode).
  scope :linked_to_income, lambda { |except_operation_id: nil|
    q = joins(:operation).where(operations: { sign: '+' })
    q = q.where.not(operation_id: except_operation_id) if except_operation_id
    q
  }

  after_create :touch_sibling_operations
  after_destroy :touch_sibling_operations
  after_create :sync_withdrawal_complete
  after_destroy :sync_withdrawal_complete

  private

  # The other operations linked to the same withdrawal embed its remaining
  # amount in their cached JSON: touch them so the cache is invalidated.
  def touch_sibling_operations
    Operation.joins(:operation_withdrawals)
      .where(operation_withdrawals: { withdrawal_id: withdrawal_id })
      .where.not(id: operation_id)
      .update_all(updated_at: Time.current)
  end

  def sync_withdrawal_complete
    withdrawal.sync_complete_flag!
  end
end
