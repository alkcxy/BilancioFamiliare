class ReplaceAccountsKindWithIban < ActiveRecord::Migration[8.1]
  def change
    # kind is no longer referenced by any model code and the table is empty
    safety_assured do
      remove_column :accounts, :kind, :string, null: false, default: 'other'
    end
    add_column :accounts, :iban, :string
    add_index :accounts, :iban, unique: true
  end
end
