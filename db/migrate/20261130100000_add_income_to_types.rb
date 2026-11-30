class AddIncomeToTypes < ActiveRecord::Migration[8.1]
  def up
    add_column :types, :income, :boolean, default: false, null: false
    add_index :types, :income

    # types with only credits are income categories (e.g. salary)
    execute <<~SQL
      UPDATE types SET income = 1
      WHERE id IN (
        SELECT type_id FROM operations GROUP BY type_id
        HAVING SUM(sign = '-') = 0 AND SUM(sign = '+') > 0
      )
    SQL
  end

  def down
    remove_index :types, :income
    remove_column :types, :income
  end
end
