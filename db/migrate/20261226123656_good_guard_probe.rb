class GoodGuardProbe < ActiveRecord::Migration[8.1]
  def change
    add_column :operations, :guard_probe_note, :string
  end
end
