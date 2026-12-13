class CreateRecurrenceRules < ActiveRecord::Migration[8.1]
  def change
    create_table :recurrence_rules do |t|
      t.references :operation, null: false, foreign_key: true, index: { unique: true }
      t.json :rule, null: false
      t.boolean :active, null: false, default: true
      t.timestamps
    end
  end
end
