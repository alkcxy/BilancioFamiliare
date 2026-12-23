# Statistics computed on movements. The signed amount follows the direction
# decisions: costs positive, refunds and income negative, internal movements
# between spendable accounts never count. Orphan movements fall back to the
# stored legacy sign. Movements without a category never count.
module MovementStatistics
  extend ActiveSupport::Concern

  SIGNED_AMOUNT_SQL = <<~SQL.squish.freeze
    CASE
      WHEN movements.from_account_id IS NULL AND movements.to_account_id IS NULL
        THEN IF(movements.sign = '-', movements.amount, -movements.amount)
      WHEN movements.from_account_id IS NULL THEN -movements.amount
      WHEN from_accounts.kind = 'investment' THEN -movements.amount
      WHEN movements.to_account_id IS NULL THEN movements.amount
      WHEN to_accounts.kind = 'investment' THEN movements.amount
      ELSE 0
    END
  SQL

  DIRECTION_JOINS = <<~SQL.squish.freeze
    LEFT JOIN accounts from_accounts ON from_accounts.id = movements.from_account_id
    LEFT JOIN accounts to_accounts ON to_accounts.id = movements.to_account_id
  SQL

  class_methods do
    # Base scope for statistics: only movements with a category, with the
    # account joins needed by SIGNED_AMOUNT_SQL. Callers add their filters.
    def stats_scope
      where.not(type_id: nil).joins(DIRECTION_JOINS)
    end

    def net_spending(relation, spending_type_ids)
      relation.where.not(type_id: nil).joins(DIRECTION_JOINS)
              .where(type_id: spending_type_ids).sum(SIGNED_AMOUNT_SQL).to_f
    end

    # Same net spending as legacy, grouped per master type.
    def spending_by_type(relation, spending_type_ids)
      sums = signed_sums_grouped(relation.where(type_id: spending_type_ids).joins(:type), "types.master_type_id")
      names = Type.where(id: sums.keys).index_by(&:id)
      sums.map { |master_id, amount| { type_id: master_id, name: names[master_id]&.name || "Altro", amount: amount.to_f } }
          .sort_by { |row| -row[:amount] }
    end

    # Same net spending as spending_by_type, but grouped per leaf type.
    # Virtual planned occurrences are merged in when present.
    def spending_by_type_detail(relation, spending_type_ids, planned = [])
      sums = signed_sums_grouped(relation.where(type_id: spending_type_ids), "movements.type_id")
      planned.each do |o|
        next unless spending_type_ids.include?(o.type_id)

        sums[o.type_id] = (sums[o.type_id] || 0) + signed_amount(o)
      end
      names = Type.where(id: sums.keys).index_by(&:id)
      sums.map { |type_id, amount| { type_id: type_id, name: names[type_id]&.name || "Altro", amount: amount.to_f } }
          .sort_by { |row| -row[:amount] }
    end

    # Savings vs limits card: enabled master categories with a limit, spending
    # grouped by master type.
    def period_savings(year, month)
      types = Type.all.index_by(&:id)
      period_ops = (month ? by_month(year, month) : where(year: year))
                   .where.not(type_id: nil).includes(:type, :from_account, :to_account)
      limit_of = ->(t) { month ? effective_monthly_limit(t, year, month) : yearly_limit(t, year) }
      limited = Type.where(disabled: false).select { |t| (t.master_type_id || t.id) == t.id }.filter_map do |t|
        l = limit_of.call(t)
        l&.positive? ? { id: t.id, name: t.name, limit: l.round(2) } : nil
      end
      spent_by_master = Hash.new(0.0)
      period_ops.each do |o|
        spent_by_master[types[o.type_id]&.master_type_id || o.type_id] += signed_amount(o)
      end
      rows_all = limited.map do |x|
        spent = spent_by_master[x[:id]].round(2)
        saved = (x[:limit] - spent).round(2)
        { type_id: x[:id], name: x[:name], limit: x[:limit], spent: spent, saved: saved, pct: (saved / x[:limit] * 100).round(2) }
      end
      saved_rows = rows_all.select { |r| r[:saved].positive? }.sort_by { |r| [-r[:saved], r[:name]] }
      rows = saved_rows.first(5)
      rest = saved_rows.drop(5)
      altro = nil
      if rest.any?
        altro = {
          type_id: -1, name: "Altro",
          limit: rest.sum { |r| r[:limit] }.round(2),
          spent: rest.sum { |r| r[:spent] }.round(2),
          saved: rest.sum { |r| r[:saved] }.round(2),
          pct: (rest.sum { |r| r[:saved] } / rest.sum { |r| r[:limit] } * 100).round(2)
        }
      end
      total_limit = limited.sum { |x| x[:limit] }.round(2)
      total_spent = limited.sum { |x| spent_by_master[x[:id]] }.round(2)
      variance = (total_limit - total_spent).round(2)
      { rows: rows, altro: altro, total_limit: total_limit, total_spent: total_spent, variance: variance, over: variance.negative? }
    end

    # Debits only, grouped per type: used by the top spending cards.
    def sum_expenses_by_type(ops)
      ops.select { |o| signed_amount(o).positive? }
         .group_by(&:type_id)
         .transform_values { |list| list.sum { |o| o.amount.to_f } }
    end

    def limit_entries(type)
      raw = type.spending_limit
      raw_entries = if raw.is_a?(Array)
                      raw
                    else
                      (raw.is_a?(Hash) ? raw.values : [])
                    end
      raw_entries.filter_map do |e|
        next unless e.is_a?(Hash)

        y = e["year"] || e[:year]
        m = e["month"] || e[:month]
        a = e["amount"] || e[:amount]
        next unless y.is_a?(Numeric) && m.is_a?(Numeric) && a.is_a?(Numeric)
        next unless m.to_i.between?(1, 12) && y.to_i >= 2000

        { year: y.to_i, month: m.to_i, amount: a.to_f }
      end
    end

    # effective monthly limit at (year, month): latest dated entry valid from its
    # (year, month) onward, spending_roof as fallback
    def effective_monthly_limit(type, year, month)
      e = limit_entries(type).select { |x| x[:year] < year || (x[:year] == year && x[:month] <= month) }
                             .max_by { |x| [x[:year], x[:month]] }
      e ? e[:amount] : type.spending_roof&.to_f
    end

    def monthly_limit_avg_for_year(type, year)
      total = (1..12).sum { |m| effective_monthly_limit(type, year, m) || 0 }
      (total / 12).round(2)
    end

    # sum of the 12 effective monthly limits of the year, nil when no month has one
    def yearly_limit(type, year)
      vals = (1..12).map { |m| effective_monthly_limit(type, year, m) }
      vals.any? ? vals.compact.sum.round(2) : nil
    end

    # Limits over all active types (disabled never count), even without
    # spending in the period (e.g. planning a future year).
    def limits_vs_income(today, avg_monthly_income)
      by_type = Type.where("master_type_id = types.id").where(disabled: false).filter_map do |t|
        avg = monthly_limit_avg_for_year(t, today.year)
        avg.positive? ? { type_id: t.id, name: t.name, amount: avg.to_f } : nil
      end.sort_by { |row| -row[:amount] }
      total = by_type.sum(0.0) { |row| row[:amount] }.round(2)
      {
        year: today.year,
        income_ref: avg_monthly_income.to_f,
        total_limit: total,
        over: total > avg_monthly_income,
        by_type: by_type
      }
    end

    def period_limits(year, income_ref)
      by_type = Type.where(disabled: false).filter_map do |t|
        avg = monthly_limit_avg_for_year(t, year)
        avg.positive? ? { type_id: t.id, name: t.name, amount: avg.to_f } : nil
      end.sort_by { |row| -row[:amount] }
      total = by_type.sum(0.0) { |row| row[:amount] }.round(2)
      {
        year: year,
        income_ref: income_ref.to_f,
        total_limit: total,
        over: total > income_ref,
        by_type: by_type
      }
    end

    private

    # Grouped sums cannot pass the long CASE expression to ActiveRecord sum:
    # the generated column alias exceeds the MySQL alias length limit and the
    # value is read back as nil. Wrap the relation in a derived table with a
    # short alias instead. Ungrouped sums are safe (read positionally).
    def signed_sums_grouped(relation, group_column)
      inner = relation.where.not(type_id: nil).joins(DIRECTION_JOINS)
                      .select("movements.type_id AS type_id, #{group_column} AS grp, (#{SIGNED_AMOUNT_SQL}) AS signed")
      connection.select_all("SELECT grp, SUM(signed) AS total FROM (#{inner.to_sql}) sub GROUP BY grp")
                .to_h { |row| [row["grp"], row["total"].to_f] }
    end
  end
end
