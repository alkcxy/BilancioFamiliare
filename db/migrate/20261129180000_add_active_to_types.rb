class AddActiveToTypes < ActiveRecord::Migration[8.1]
  def change
    add_column :types, :active, :boolean, default: true, null: false
    add_index :types, :active
  end
end
