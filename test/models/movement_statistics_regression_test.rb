require "test_helper"

# Regression test for the ported statistics with hand-computed expectations on
# a small dataset. The full parity against the legacy implementations was
# verified during the cutover (see docs/piano-229.md).
class MovementStatisticsRegressionTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @bank = Account.create!(user: @user, name: "Banca Regr", kind: "bank",
                            opening_date: Date.new(2020, 1, 1), opening_balance: 100_000)
    @food = Type.create!(name: "Cibo Regr", spending_limit: [{ "year" => 2026, "month" => 1, "amount" => 400 }])
    @fun = Type.create!(name: "Svago Regr")
    @salary = Type.create!(name: "Stipendio Regr", income: true)

    mov(Date.new(2026, 6, 10), 300, from: @bank, to: nil, type: @food)
    mov(Date.new(2026, 6, 12), 50, from: nil, to: @bank, type: @food) # refund
    mov(Date.new(2026, 6, 11), 200, from: @bank, to: nil, type: @fun)
    mov(Date.new(2026, 6, 15), 1200, from: nil, to: @bank, type: @salary)
    mov(Date.new(2026, 5, 10), 250, from: @bank, to: nil, type: @food)
    mov(Date.new(2026, 5, 15), 1200, from: nil, to: @bank, type: @salary)
  end

  def mov(date, amount, from:, to:, type:)
    Movement.create!(user_id: @user.id, date: date, amount: amount,
                     from_account_id: from&.id, to_account_id: to&.id, type_id: type&.id)
  end

  test "spending_type_ids lists the categories with cost movements" do
    assert_equal [@food.id, @fun.id].sort, Movement.spending_type_ids.sort
  end

  test "net_spending nets refunds and ignores income" do
    ids = Movement.spending_type_ids
    assert_equal 450.0, Movement.net_spending(Movement.by_month(2026, 6), ids)
    assert_equal 250.0, Movement.net_spending(Movement.by_month(2026, 5), ids)
  end

  test "income_sum counts only income-direction movements of pure-income types" do
    ids = Movement.spending_type_ids
    assert_equal 1200.0, Movement.income_sum(Movement.by_month(2026, 6), ids)
    assert_equal 2400.0, Movement.income_sum(Movement.where(year: 2026), ids)
  end

  test "avg_monthly_income_12m averages the trailing window" do
    travel_to Date.new(2026, 6, 15) do
      assert_equal 200.0, Movement.avg_monthly_income_12m(Date.current, Movement.spending_type_ids)
    end
  end

  test "spending_by_type groups net spending per master category" do
    ids = Movement.spending_type_ids
    assert_equal [
      { type_id: @food.id, name: "Cibo Regr", amount: 250.0 },
      { type_id: @fun.id, name: "Svago Regr", amount: 200.0 }
    ], Movement.spending_by_type(Movement.by_month(2026, 6), ids)
  end

  test "income_by_user sums income movements per user" do
    assert_equal [{ user_id: @user.id, name: @user.name, amount: 2400.0 }], Movement.income_by_user(2026)
  end

  test "period_savings compares spending with the category limits" do
    savings = Movement.period_savings(2026, 6)
    assert_equal 400.0, savings[:total_limit]
    assert_equal 250.0, savings[:total_spent]
    assert_equal 150.0, savings[:variance]
    assert_not savings[:over]
    assert_equal 1, savings[:rows].size
    row = savings[:rows].first
    assert_equal @food.id, row[:type_id]
    assert_equal 400.0, row[:limit]
    assert_equal 250.0, row[:spent]
    assert_equal 150.0, row[:saved]
  end

  test "spending_limit_status nets the category movements" do
    status = Movement.spending_limit_status(type: @food, date: Date.new(2026, 6, 14), amount: 50, direction: "cost")
    # june: 300 cost - 50 refund + 50 new = 300 net (the gross total would be 350)
    assert_equal 300.0, status[:total_month]
    # year: 300 - 50 + 250 + 50 = 550 over 6 months
    assert_in_delta 91.67, status[:avg_month], 0.01
    assert_equal({ amount: 400.0, from: "2026-01" }, status[:limit])
    assert_nil status[:cap]
    assert_nil status[:roof]
  end

  test "period_summary reports spending, limits and savings for a month" do
    travel_to Date.new(2026, 6, 15) do
      summary = Movement.period_summary(year: 2026, month: 6)
      assert_equal 2026, summary[:year]
      assert_equal 6, summary[:month]
      assert_not summary[:consolidated]
      assert_equal 200.0, summary[:spending][:income_ref]
      assert_equal 450.0, summary[:spending][:total_spending]
      assert summary[:spending][:over]
      assert_equal [
        { type_id: @food.id, name: "Cibo Regr", amount: 250.0 },
        { type_id: @fun.id, name: "Svago Regr", amount: 200.0 }
      ], summary[:spending][:by_type]
      assert_equal 0.0, summary[:spending][:planned_total]
      assert_equal 400.0, summary[:limits][:total_limit]
      assert summary[:limits][:over]
      assert_equal 400.0, summary[:savings][:total_limit]
      assert_equal [{ user_id: @user.id, name: @user.name, amount: 2400.0 }], summary[:income_by_user]
    end
  end

  test "spending_vs_income reports the current month and year" do
    travel_to Date.new(2026, 6, 15) do
      sv = Movement.spending_vs_income
      assert_equal 200.0, sv[:avg_monthly_income_12m]
      assert_equal 450.0, sv[:current_month][:total_spending]
      assert sv[:current_month][:over]
      assert_equal 2400.0, sv[:current_year][:income]
      assert_equal 700.0, sv[:current_year][:total_spending]
      assert_not sv[:current_year][:over]
      assert_equal [{ user_id: @user.id, name: @user.name, amount: 2400.0 }], sv[:current_year_by_user]
    end
  end

  test "chart_data groups movements by direction" do
    travel_to Date.new(2026, 6, 15) do
      chart = Movement.chart_data([2026], month: 6)
      assert_equal ["2026"], chart[:per_year][:labels]
      datasets = chart[:per_year][:datasets]
      assert_equal(%w[Entrate Uscite], datasets.map { |d| d[:label] })
      assert_equal [2450.0], datasets[0][:data]
      assert_equal [750.0], datasets[1][:data]
      assert_equal 500.0, chart[:saldo_today]
      assert_equal 30, chart[:per_day][:labels].size
    end
  end

  test "forecast_12m blends averages and limits over the next twelve months" do
    travel_to Date.new(2026, 6, 15) do
      forecast = Movement.forecast_12m
      assert_equal 12, forecast[:months].size
      assert_equal 200.0, forecast[:avg_monthly_income_12m]
      june = forecast[:months].first
      assert_equal 2026, june[:year]
      assert_equal 6, june[:month]
      # hand-computed: food average 550/12 = 45.83 (below the 400 limit, no
      # blend), fun average 200/12 = 16.67, no recurrences
      food = june[:by_type].find { |e| e[:type_id] == @food.id }
      assert_equal 45.83, food[:amount]
      assert_equal 45.83, food[:average]
      assert_equal 400.0, food[:limit]
      assert_equal 0.0, food[:recurrence]
      fun = june[:by_type].find { |e| e[:type_id] == @fun.id }
      assert_equal 16.67, fun[:amount]
      assert_nil fun[:limit]
      assert_equal 62.5, june[:total]
      assert_equal 200.0, june[:income]
      assert_equal 137.5, june[:balance]
      assert_not june[:over]
      # no recurrences anywhere: every month is the same
      assert_equal 750.0, forecast[:total_forecast_12m]
      assert_equal 2400.0, forecast[:income_forecast_12m]
      assert_equal 1650.0, forecast[:balance_12m]
    end
  end

  test "forecast_12m projects a recurring income and excludes the master from the average" do
    master = mov(Date.new(2026, 7, 1), 1000, from: nil, to: @bank, type: @salary)
    master.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "day_of_month" => 1, "last_date" => nil }, active: true)

    travel_to Date.new(2026, 6, 15) do
      forecast = Movement.forecast_12m
      june = forecast[:months].find { |m| m[:year] == 2026 && m[:month] == 6 }
      july = forecast[:months].find { |m| m[:year] == 2026 && m[:month] == 7 }
      # june has no recurrence yet: only the historical average income
      assert_equal 200.0, june[:income]
      assert_equal 0.0, june[:income_recurrences]
      # july projects the master itself as a recurrence on top of the average
      assert_equal 1000.0, july[:income_recurrences]
      assert_equal 1200.0, july[:income]
      # the master is excluded from the historical average: it stays 200
      assert_equal 200.0, forecast[:avg_monthly_income_12m]
      # 12 months: jun 200 + jul..may 1200 each
      assert_equal 13_400.0, forecast[:income_forecast_12m]
      assert_equal 1116.67, forecast[:avg_monthly_income_forecast]
    end
  end
end
