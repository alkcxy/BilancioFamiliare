class AddDescriptionToAccounts < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :description, :text
  end
end
