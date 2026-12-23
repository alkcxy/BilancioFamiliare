class CopyOperationsAndTransfersToMovements < ActiveRecord::Migration[8.1]
  def up
    # Copy into the new empty movements table only: the SELECTs on the legacy
    # tables are non-locking consistent reads, the INSERTs lock no legacy table.
    safety_assured { LegacyMovementCopy.copy_all }
  end

  def down
    safety_assured { execute "DELETE FROM movements" }
  end
end
