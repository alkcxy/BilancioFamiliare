class CreateOperationWithdrawals < ActiveRecord::Migration[8.1]
  def change
    create_table :operation_withdrawals do |t|
      t.belongs_to :operation, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.belongs_to :withdrawal, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :operation_withdrawals, [:operation_id, :withdrawal_id], unique: true
  end
end
