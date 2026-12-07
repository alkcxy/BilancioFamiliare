class AddCashToAccounts < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :cash, :boolean, null: false, default: false
  end
end
