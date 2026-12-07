class AddAutoAndAccountRefToWithdrawals < ActiveRecord::Migration[8.1]
  def change
    add_column :withdrawals, :auto, :boolean, null: false, default: false unless column_exists?(:withdrawals, :auto)
    unless foreign_key_exists?(:withdrawals, :accounts)
      add_reference :withdrawals, :account, null: true, foreign_key: { on_delete: :nullify }
    end
  end
end
