class RenameActiveToDisabledOnTypes < ActiveRecord::Migration[8.1]
  # MySQL renames the column index automatically with rename_column
  def up
    return if column_exists?(:types, :disabled)
    rename_column :types, :active, :disabled
    execute 'UPDATE types SET disabled = NOT disabled'
    change_column :types, :disabled, :boolean, default: false, null: false
    # jbuilder cache keys use types.updated_at: bump it to invalidate stale fragments
    execute 'UPDATE types SET updated_at = UTC_TIMESTAMP()'
  end

  def down
    return unless column_exists?(:types, :disabled)
    change_column :types, :disabled, :boolean, default: true, null: false
    execute 'UPDATE types SET disabled = NOT disabled'
    rename_column :types, :disabled, :active
    execute 'UPDATE types SET updated_at = UTC_TIMESTAMP()'
  end
end
