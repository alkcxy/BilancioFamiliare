class DropWithdrawalsAndOperationWithdrawals < ActiveRecord::Migration[8.1]
  def up
    # Historical cash links are no longer read: balances and movements only
    # count date >= opening_date, so dropping the tables changes no balance.
    safety_assured do
      drop_table :operation_withdrawals
      drop_table :withdrawals
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
