class DropLegacyTablesForeignKeys < ActiveRecord::Migration[8.1]
  # The legacy tables are decommissioned: the app reads and writes movements
  # only. Their foreign keys would block account and type destroys while the
  # tables still hold historical rows; the tables themselves are dropped in
  # the next release.
  def change
    remove_foreign_key :operation_withdrawals, :operations
    remove_foreign_key :operation_withdrawals, :withdrawals
    remove_foreign_key :operations, :accounts
    remove_foreign_key :operations, :types
    remove_foreign_key :operations, :users
    remove_foreign_key :transfers, :accounts, column: :from_account_id
    remove_foreign_key :transfers, :accounts, column: :to_account_id
    remove_foreign_key :transfers, :users
    remove_foreign_key :withdrawals, :accounts
  end
end
