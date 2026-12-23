class CopyOperationsAndTransfersToMovements < ActiveRecord::Migration[8.1]
  def up
    # Copies into the new empty movements table only: the SELECTs on the legacy
    # tables are non-locking consistent reads, the INSERTs lock no legacy table.
    safety_assured do
      # Operations keep their id, so source_operation_id and recurrence_rules
      # keep pointing at the same rows. The sign maps to the null side:
      # '-' (money out) -> from_account, '+' (money in) -> to_account.
      execute <<~SQL
        INSERT INTO movements (id, from_account_id, to_account_id, type_id, user_id, amount, date, year, month, day, note, raw_note, source_movement_id, created_at, updated_at)
        SELECT id,
               IF(sign = '-', account_id, NULL),
               IF(sign = '+', account_id, NULL),
               type_id, user_id, amount, date, year, month, day, note, raw_note, source_operation_id, created_at, updated_at
        FROM operations
      SQL

      # Transfers get shifted ids (nothing references transfers.id via FK).
      # The shift is max(operations.id) at copy time, so the mapping stays auditable.
      execute <<~SQL
        INSERT INTO movements (id, from_account_id, to_account_id, type_id, user_id, amount, date, year, month, day, note, raw_note, source_movement_id, created_at, updated_at)
        SELECT id + COALESCE((SELECT MAX(id) FROM operations), 0),
               from_account_id, to_account_id, NULL, user_id, amount, date, year, month, day, note, NULL, NULL, created_at, updated_at
        FROM transfers
      SQL

      max_id = select_value("SELECT COALESCE(MAX(id), 0) FROM movements").to_i
      execute "ALTER TABLE movements AUTO_INCREMENT = #{max_id + 1}"
    end
  end

  def down
    safety_assured { execute "DELETE FROM movements" }
  end
end
