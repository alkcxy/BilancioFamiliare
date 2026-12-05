class RemoveUniqueIndexOnAccountsIban < ActiveRecord::Migration[8.1]
  def change
    remove_index :accounts, :iban
  end
end
