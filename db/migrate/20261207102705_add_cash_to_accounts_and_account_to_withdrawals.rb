class AddCashToAccountsAndAccountToWithdrawals < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :cash, :boolean, null: false, default: false
    add_column :withdrawals, :auto, :boolean, null: false, default: false
    add_reference :withdrawals, :account, null: true, foreign_key: { on_delete: :nullify }
  end
end
