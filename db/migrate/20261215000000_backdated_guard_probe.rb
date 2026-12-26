class BackdatedGuardProbe < ActiveRecord::Migration[8.1]
  def change
    add_column :operations, :backdated_probe, :string
  end
end
