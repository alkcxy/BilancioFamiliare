class AddAccountToOperations < ActiveRecord::Migration[8.1]
  def change
    add_reference :operations, :account, null: true, foreign_key: true
  end
end
