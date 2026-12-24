class DropLegacyTablesForeignKeys < ActiveRecord::Migration[8.1]
  # The legacy tables are decommissioned: the app reads and writes movements
  # only. Removals are guarded because databases that applied the withdrawals
  # drop (master since 2026-12-19) no longer have those tables.
  def change
    remove_foreign_key :operation_withdrawals, :operations if table_exists?(:operation_withdrawals)
    remove_foreign_key :operation_withdrawals, :withdrawals if table_exists?(:operation_withdrawals)
    remove_foreign_key :operations, :accounts if table_exists?(:operations)
    remove_foreign_key :operations, :types if table_exists?(:operations)
    remove_foreign_key :operations, :users if table_exists?(:operations)
    remove_foreign_key :transfers, :accounts, column: :from_account_id if table_exists?(:transfers)
    remove_foreign_key :transfers, :accounts, column: :to_account_id if table_exists?(:transfers)
    remove_foreign_key :transfers, :users if table_exists?(:transfers)
    remove_foreign_key :withdrawals, :accounts if table_exists?(:withdrawals)
  end
end
