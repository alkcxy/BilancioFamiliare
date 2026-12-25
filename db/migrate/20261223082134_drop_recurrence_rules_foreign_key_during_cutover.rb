class DropRecurrenceRulesForeignKeyDuringCutover < ActiveRecord::Migration[8.1]
  def up
    # During the cutover both legacy and Movement code write recurrence rules,
    # and new ids exist on only one side, so no foreign key can hold. The
    # foreign key to movements is re-added when the legacy tables are dropped.
    remove_foreign_key :recurrence_rules, :movements
  end

  def down
    add_foreign_key :recurrence_rules, :movements, column: :operation_id
  end
end
