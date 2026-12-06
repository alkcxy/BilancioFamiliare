class CreateAccounts < ActiveRecord::Migration[8.1]
  def change
    create_table :accounts do |t|
      t.string :name, null: false
      t.string :kind, null: false, default: 'other'

      t.timestamps
    end
    add_index :accounts, :name, unique: true
  end
end
