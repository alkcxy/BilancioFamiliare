class AddWithdrawalToOperations < ActiveRecord::Migration[8.1]
  def change
    add_column :operations, :withdrawal_id, :bigint
    add_index :operations, :withdrawal_id
    add_foreign_key :operations, :withdrawals
  end
end
