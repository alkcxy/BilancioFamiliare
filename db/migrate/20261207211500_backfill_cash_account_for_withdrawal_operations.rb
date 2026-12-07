class BackfillCashAccountForWithdrawalOperations < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      execute <<~SQL
      UPDATE operations
      SET account_id = (SELECT MIN(id) FROM accounts WHERE cash = TRUE)
      WHERE account_id IS NULL
        AND EXISTS (
          SELECT 1 FROM operation_withdrawals
          WHERE operation_withdrawals.operation_id = operations.id
        )
      SQL
    end
  end

  def down
  end
end
