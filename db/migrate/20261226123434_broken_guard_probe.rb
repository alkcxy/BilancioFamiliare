class BrokenGuardProbe < ActiveRecord::Migration[8.1]
  def change
    remove_foreign_key :tabella_inesistente, :operations
  end
end
