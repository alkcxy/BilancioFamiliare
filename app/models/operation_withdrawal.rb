class OperationWithdrawal < ApplicationRecord
  belongs_to :operation, touch: true
  belongs_to :withdrawal, touch: true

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
