class CreateTransfers < ActiveRecord::Migration[8.1]
  def change
    create_table :transfers, charset: 'utf8mb4', collation: 'utf8mb4_general_ci' do |t|
      t.bigint :from_account_id
      t.bigint :to_account_id
      t.decimal :amount, precision: 12, scale: 2, null: false
      t.date :date, null: false
      t.integer :year, null: false
      t.integer :month, null: false
      t.integer :day, null: false
      t.references :user, null: false, foreign_key: true
      t.string :note

      t.timestamps
    end
    add_index :transfers, :from_account_id
    add_index :transfers, :to_account_id
    add_index :transfers, :date
    add_index :transfers, :year
    add_index :transfers, :month
    add_foreign_key :transfers, :accounts, column: :from_account_id
    add_foreign_key :transfers, :accounts, column: :to_account_id
  end
end
