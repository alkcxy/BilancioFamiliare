class AddFieldsToAccounts < ActiveRecord::Migration[8.1]
  def change
    add_reference :accounts, :user, null: true, foreign_key: true
    add_column :accounts, :kind, :string, null: false, default: 'bank'
    add_column :accounts, :allow_negative, :boolean, null: false, default: false
    add_column :accounts, :opening_balance, :decimal, precision: 12, scale: 2, null: false, default: 0
    add_column :accounts, :opening_date, :date, null: false, default: Date.new(2027, 1, 1)
    safety_assured do
      execute "UPDATE accounts SET kind = 'cash' WHERE cash = 1"
      remove_column :accounts, :cash
    end
  end
end
