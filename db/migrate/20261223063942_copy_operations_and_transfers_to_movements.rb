class CopyOperationsAndTransfersToMovements < ActiveRecord::Migration[8.1]
  # Self-contained on purpose: migrations are immutable history, so the SQL
  # lives here and not in an application service that a future release could
  # remove. Copy into the new empty movements table only: the SELECTs on the
  # legacy tables are non-locking consistent reads, the INSERTs lock no legacy
  # table. Operations keep their id, so source_operation_id and recurrence
  # rules keep pointing at the same rows. Transfers get ids shifted by the max
  # operation id.
  def up
    safety_assured do
      execute <<~SQL
        INSERT INTO movements (id, from_account_id, to_account_id, type_id, user_id, amount, date, year, month, day, note, raw_note, source_movement_id, sign, created_at, updated_at)
        SELECT id,
               IF(sign = '-', account_id, NULL),
               IF(sign = '+', account_id, NULL),
               type_id, user_id, amount, date, year, month, day, note, raw_note, source_operation_id,
               IF(account_id IS NULL, sign, NULL), created_at, updated_at
        FROM operations
      SQL
      execute <<~SQL
        INSERT INTO movements (id, from_account_id, to_account_id, type_id, user_id, amount, date, year, month, day, note, raw_note, source_movement_id, created_at, updated_at)
        SELECT id + COALESCE((SELECT MAX(id) FROM operations), 0),
               from_account_id, to_account_id, NULL, user_id, amount, date, year, month, day, note, NULL, NULL, created_at, updated_at
        FROM transfers
      SQL
    end
  end

  def down
    safety_assured { execute "DELETE FROM movements" }
  end
end
