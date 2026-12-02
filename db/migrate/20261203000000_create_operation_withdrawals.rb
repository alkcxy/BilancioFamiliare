class CreateOperationWithdrawals < ActiveRecord::Migration[8.1]
  def change
    create_table :operation_withdrawals do |t|
      t.belongs_to :operation, null: false, foreign_key: true, index: false
      t.belongs_to :withdrawal, null: false, foreign_key: true, index: false
      t.timestamps
    end
    add_index :operation_withdrawals, [:operation_id, :withdrawal_id], unique: true

    remove_foreign_key :operations, :withdrawals
    remove_index :operations, :withdrawal_id
    remove_column :operations, :withdrawal_id
  end
end
