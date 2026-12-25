class RepointRecurrenceRulesToMovements < ActiveRecord::Migration[8.1]
  def up
    # Operations keep their ids in movements, so existing operation_id values
    # are already valid movement ids: only the foreign key target changes.
    remove_foreign_key :recurrence_rules, :operations
    add_foreign_key :recurrence_rules, :movements, column: :operation_id
  end

  def down
    remove_foreign_key :recurrence_rules, :movements
    add_foreign_key :recurrence_rules, :operations, column: :operation_id
  end
end
