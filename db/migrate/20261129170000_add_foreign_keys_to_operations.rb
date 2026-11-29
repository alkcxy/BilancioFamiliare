class AddForeignKeysToOperations < ActiveRecord::Migration[8.1]
  def change
    change_column :operations, :type_id, :bigint
    change_column :operations, :user_id, :bigint
    add_foreign_key :operations, :types
    add_foreign_key :operations, :users
  end
end
