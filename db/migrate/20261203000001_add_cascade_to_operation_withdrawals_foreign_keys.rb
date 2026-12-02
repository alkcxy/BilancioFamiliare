class AddCascadeToOperationWithdrawalsForeignKeys < ActiveRecord::Migration[8.1]
  def change
    remove_foreign_key :operation_withdrawals, :operations
    remove_foreign_key :operation_withdrawals, :withdrawals
    add_foreign_key :operation_withdrawals, :operations, on_delete: :cascade
    add_foreign_key :operation_withdrawals, :withdrawals, on_delete: :cascade
  end
end
