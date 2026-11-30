class RenameActiveToDisabledOnTypes < ActiveRecord::Migration[8.1]
  # MySQL renames the column index automatically with rename_column
  def up
    return if column_exists?(:types, :disabled)
    rename_column :types, :active, :disabled
    execute 'UPDATE types SET disabled = NOT disabled'
    change_column :types, :disabled, :boolean, default: false, null: false
  end

  def down
    return unless column_exists?(:types, :disabled)
    change_column :types, :disabled, :boolean, default: true, null: false
    execute 'UPDATE types SET disabled = NOT disabled'
    rename_column :types, :disabled, :active
  end
end
