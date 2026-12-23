require "test_helper"

# Full parity between the legacy Operation statistics and the Movement
# implementations on the same logical data (legacy rows copied to movements).
class MovementStatisticsParityTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @bank = Account.create!(user: @user, name: "Banca Parity", kind: "bank",
                            opening_date: Date.new(2020, 1, 1), opening_balance: 100_000)
    @food = Type.create!(name: "Alimentari Parity", spending_limit: [
                           { "year" => 2026, "month" => 1, "amount" => 400 }
                         ])
    @fun = Type.create!(name: "Svago Parity")
    @salary = Type.create!(name: "Stipendio Parity", income: true)
  end

  def op(date, amount, sign, type:, account: @bank)
    o = Operation.new(user_id: @user.id, date: date, amount: amount, sign: sign,
                      type_id: type.id, account_id: account&.id)
    account.nil? ? o.save!(validate: false) : o.save!
    o
  end

  def seed_data
    # 12 months of income jul 2025 .. jun 2026
    (0..11).each do |i|
      op(Date.new(2026, 6, 15) - i.months, 1200, "+", type: @salary)
    end
    op(Date.new(2026, 6, 10), 300, "-", type: @food)
    op(Date.new(2026, 6, 11), 200, "-", type: @fun)
    op(Date.new(2026, 6, 12), 50, "+", type: @food) # refund
    op(Date.new(2026, 5, 10), 250, "-", type: @food)
    op(Date.new(2026, 1, 10), 100, "-", type: @food)
    op(Date.new(2025, 12, 10), 80, "-", type: @fun)
    op(Date.new(2026, 6, 13), 30, "-", type: @fun, account: nil) # orphan debit
    # recurring master: monthly food expense from 2026-06-20
    master = op(Date.new(2026, 6, 20), 60, "-", type: @food)
    RecurrenceRule.create!(operation_id: master.id, active: true,
                           rule: { "interval" => 1, "type" => 3, "day_of_month" => 20 })
  end

  def copy!
    Movement.delete_all
    LegacyMovementCopy.copy_all
  end

  def both
    seed_data
    copy!
  end

  test "avg_monthly_income_12m matches legacy" do
    both
    today = Date.new(2026, 6, 15)
    assert_equal Operation.avg_monthly_income_12m(today, Operation.spending_type_ids),
                 Movement.avg_monthly_income_12m(today, Movement.spending_type_ids)
  end

  test "income_by_user matches legacy" do
    both
    assert_equal Operation.income_by_user(2026), Movement.income_by_user(2026)
  end

  test "period_summary matches legacy for a month" do
    both
    travel_to Date.new(2026, 6, 15) do
      legacy = Operation.period_summary(year: 2026, month: 6)
      assert legacy[:spending][:total_spending].positive?
      assert legacy[:spending][:by_type].any?
      assert_equal legacy, Movement.period_summary(year: 2026, month: 6)
    end
  end

  test "period_summary matches legacy for a year" do
    both
    travel_to Date.new(2026, 6, 15) do
      assert_equal Operation.period_summary(year: 2026),
                   Movement.period_summary(year: 2026)
    end
  end

  test "period_summary matches legacy for a future period with planned occurrences" do
    both
    travel_to Date.new(2026, 6, 15) do
      legacy = Operation.period_summary(year: 2026, month: 8)
      assert legacy[:spending][:planned_total].positive?
      assert_equal legacy, Movement.period_summary(year: 2026, month: 8)
    end
  end

  test "spending_vs_income matches legacy" do
    both
    travel_to Date.new(2026, 6, 15) do
      assert_equal Operation.spending_vs_income, Movement.spending_vs_income
    end
  end

  test "forecast_12m matches legacy" do
    both
    travel_to Date.new(2026, 6, 15) do
      legacy = Operation.forecast_12m
      assert legacy[:total_forecast_12m].positive?
      assert legacy[:income_forecast_12m].positive?
      assert_equal legacy, Movement.forecast_12m
    end
  end

  test "chart_data matches legacy for years" do
    both
    legacy = Operation.chart_data([2025, 2026])
    assert(legacy[:per_year][:datasets].any? { |d| d[:data].any?(&:positive?) })
    assert_equal legacy, Movement.chart_data([2025, 2026])
  end

  test "chart_data matches legacy for a single month" do
    both
    assert_equal Operation.chart_data([2026], month: 6), Movement.chart_data([2026], month: 6)
  end

  test "chart_data matches legacy with type filter" do
    both
    assert_equal Operation.chart_data([2026], type_ids: [@food.id]),
                 Movement.chart_data([2026], type_ids: [@food.id])
  end

  test "spending_limit_status matches legacy" do
    both
    date = Date.new(2026, 6, 14)
    assert_equal Operation.spending_limit_status(type: @food, date: date, amount: 50, sign: "-"),
                 Movement.spending_limit_status(type: @food, date: date, amount: 50, sign: "-")
  end

  test "period_spending_top matches legacy" do
    both
    today = Date.new(2026, 6, 15)
    assert_equal Operation.period_spending_top(2026, 6, today),
                 Movement.period_spending_top(2026, 6, today)
  end
end
