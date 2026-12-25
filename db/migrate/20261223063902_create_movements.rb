class CreateMovements < ActiveRecord::Migration[8.1]
  def change
    create_table :movements do |t|
      t.references :from_account, null: true, foreign_key: { to_table: :accounts }
      t.references :to_account, null: true, foreign_key: { to_table: :accounts }
      t.references :type, null: true, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.decimal :amount, precision: 12, scale: 2, null: false
      t.date :date, null: false
      t.integer :year, null: false
      t.integer :month, null: false
      t.integer :day, null: false
      t.text :note
      t.text :raw_note
      t.bigint :source_movement_id
      # Only legacy orphan movements (no account on either side) carry a sign:
      # for them the direction is not derivable from the accounts.
      t.string :sign

      t.timestamps
    end

    add_index :movements, :date
    add_index :movements, :year
    add_index :movements, :month
    add_index :movements, %i[source_movement_id date], unique: true
  end
end
