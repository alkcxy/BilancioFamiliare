# Copies legacy operations and transfers into the movements table.
# Operations keep their id, so source_operation_id and recurrence rules keep
# pointing at the same rows. Transfers get ids shifted by the max operation id.
# Run once on an empty movements table.
class LegacyMovementCopy
  def self.copy_all(connection = ActiveRecord::Base.connection)
    copy_operations(connection)
    copy_transfers(connection)
  end

  def self.copy_operations(connection = ActiveRecord::Base.connection)
    connection.execute(<<~SQL)
      INSERT INTO movements (id, from_account_id, to_account_id, type_id, user_id, amount, date, year, month, day, note, raw_note, source_movement_id, sign, created_at, updated_at)
      SELECT id,
             IF(sign = '-', account_id, NULL),
             IF(sign = '+', account_id, NULL),
             type_id, user_id, amount, date, year, month, day, note, raw_note, source_operation_id,
             IF(account_id IS NULL, sign, NULL), created_at, updated_at
      FROM operations
    SQL
  end

  def self.copy_transfers(connection = ActiveRecord::Base.connection)
    connection.execute(<<~SQL)
      INSERT INTO movements (id, from_account_id, to_account_id, type_id, user_id, amount, date, year, month, day, note, raw_note, source_movement_id, created_at, updated_at)
      SELECT id + COALESCE((SELECT MAX(id) FROM operations), 0),
             from_account_id, to_account_id, NULL, user_id, amount, date, year, month, day, note, NULL, NULL, created_at, updated_at
      FROM transfers
    SQL
  end
end
