class AddSourceOperationToOperations < ActiveRecord::Migration[8.1]
  def change
    add_reference :operations, :source_operation, index: true
    add_index :operations, [:source_operation_id, :date], unique: true
  end
end
