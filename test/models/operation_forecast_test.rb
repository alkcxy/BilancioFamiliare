require "test_helper"

class OperationForecastTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @account = accounts(:one)
    Operation.delete_all
    RecurrenceRule.delete_all
    @type_in = Type.create!(name: "Stipendio", income: true)
    @type_rent = Type.create!(name: "Affitto")
    @type_food = Type.create!(name: "Spesa alimentare")
  end

  def op(sign:, amount:, type:, date:)
    Operation.create!(sign: sign, amount: amount, type_id: type.id, user_id: @user.id, account_id: @account.id, date: date)
  end

  # create the rule directly so no occurrence auto-materializes during setup
  def make_recurring(master, interval: 1, day_of_month: 1, last_date: nil)
    master.create_recurrence_rule!(rule: {
                                     "interval" => interval, "type" => 3, "week" => nil, "wday" => nil,
                                     "day_of_month" => day_of_month, "last_date" => last_date
                                   }, active: true)
  end

  test "forecast projects 12 months from recurrences plus historical averages, compared to avg income" do
    travel_to Date.new(2026, 6, 15) do
      (0..11).each { |i| op(sign: "+", amount: 1200, type: @type_in, date: Date.new(2026, 6, 10) - i.months) }
      master = op(sign: "-", amount: 800, type: @type_rent, date: Date.new(2026, 1, 1))
      make_recurring(master)
      (0..11).each { |i| op(sign: "-", amount: 300, type: @type_food, date: Date.new(2026, 6, 5) - i.months) }

      f = Operation.forecast_12m(Date.new(2026, 6, 15))
      assert_equal 12, f[:months].size
      assert_equal 1200.0, f[:avg_monthly_income_12m].to_f
      assert_in_delta 1200.0, f[:avg_monthly_income_forecast].to_f, 0.01
      assert_in_delta 1200.0 * 12, f[:income_forecast_12m].to_f, 0.01

      june = f[:months].first
      assert_equal 2026, june[:year]
      assert_equal 6, june[:month]
      assert_equal 1200.0, june[:income].to_f
      assert_equal 0.0, june[:income_recurrences].to_f
      assert_equal 1200.0, june[:income_averages].to_f

      rent = june[:by_type].find { |t| t[:type_id] == @type_rent.id }
      assert_equal "Affitto", rent[:name]
      assert_equal 800.0, rent[:recurrence].to_f
      assert_equal 0.0, rent[:average].to_f

      food = june[:by_type].find { |t| t[:type_id] == @type_food.id }
      assert_equal 300.0, food[:average].to_f
      assert_equal 0.0, food[:recurrence].to_f

      assert_equal 1100.0, june[:total].to_f
      assert_equal 100.0, june[:balance].to_f
      assert_equal false, june[:over]

      july = f[:months][1]
      assert_equal 7, july[:month]
      assert_equal 1100.0, july[:total].to_f

      assert_in_delta 1100.0 * 12, f[:total_forecast_12m].to_f, 0.01
      assert_in_delta 1200.0 * 12 - 1100.0 * 12, f[:balance_12m].to_f, 0.01
    end
  end

  test "recurrence with last_date stops projecting after it" do
    travel_to Date.new(2026, 6, 15) do
      (0..11).each { |i| op(sign: "+", amount: 1000, type: @type_in, date: Date.new(2026, 6, 10) - i.months) }
      master = op(sign: "-", amount: 500, type: @type_rent, date: Date.new(2026, 1, 1))
      make_recurring(master, last_date: "2026-07-31")

      f = Operation.forecast_12m(Date.new(2026, 6, 15))
      june = f[:months].first
      july = f[:months][1]
      august = f[:months][2]
      assert_equal 500.0, june[:total].to_f
      assert_equal 500.0, july[:total].to_f
      assert_equal 0.0, august[:total].to_f
    end
  end

  test "inactive rules and invalid intervals do not project; disabled types still count historically" do
    travel_to Date.new(2026, 6, 15) do
      (0..11).each { |i| op(sign: "+", amount: 1000, type: @type_in, date: Date.new(2026, 6, 10) - i.months) }
      master_off = op(sign: "-", amount: 500, type: @type_rent, date: Date.new(2026, 1, 1))
      make_recurring(master_off)
      master_off.recurrence_rule.update!(active: false)
      master_bad = op(sign: "-", amount: 400, type: @type_food, date: Date.new(2026, 1, 1))
      make_recurring(master_bad, interval: 0)
      # disabled type with historical debits still counts in the average
      # (history is booked while the type is enabled, then the type is disabled)
      type_old = Type.create!(name: "Vecchia categoria")
      (0..11).each { |i| op(sign: "-", amount: 60, type: type_old, date: Date.new(2026, 6, 5) - i.months) }
      type_old.update!(disabled: true)

      f = Operation.forecast_12m(Date.new(2026, 6, 15))
      june = f[:months].first
      # no rule projects: recurrences are zero everywhere
      assert_equal 0.0, june[:recurrences].to_f
      f[:months].each { |m| assert_equal 0.0, m[:recurrences].to_f }
      # invalid interval: master_bad is excluded from the average (rule active) and never projected
      assert_nil(june[:by_type].find { |t| t[:type_id] == @type_food.id })
      # deactivated rule: master_off falls back to the historical average (500/12)
      rent = june[:by_type].find { |t| t[:type_id] == @type_rent.id }
      assert_equal 0.0, rent[:recurrence].to_f
      assert_in_delta 500.0 / 12, rent[:average].to_f, 0.01
      # disabled type still counts historically
      old = june[:by_type].find { |t| t[:name] == "Vecchia categoria" }
      assert_in_delta 60.0, old[:average].to_f, 0.01
      assert_in_delta 60.0 + 500.0 / 12, june[:total].to_f, 0.01
    end
  end

  test "income recurrence projects as planned income and is excluded from the income average" do
    travel_to Date.new(2026, 6, 15) do
      (0..11).each { |i| op(sign: "+", amount: 1200, type: @type_in, date: Date.new(2026, 6, 10) - i.months) }
      salary_master = op(sign: "+", amount: 1300, type: @type_in, date: Date.new(2026, 1, 10))
      make_recurring(salary_master, day_of_month: 10)
      master = op(sign: "-", amount: 800, type: @type_rent, date: Date.new(2026, 1, 1))
      make_recurring(master)

      f = Operation.forecast_12m(Date.new(2026, 6, 15))
      june = f[:months].first
      # income = historical average (1200, master excluded) + recurrence (1300)
      assert_equal 1200.0, june[:income_averages].to_f
      assert_equal 1300.0, june[:income_recurrences].to_f
      assert_equal 2500.0, june[:income].to_f
      assert_equal 800.0, june[:total].to_f
      assert_equal 1700.0, june[:balance].to_f
      assert_equal false, june[:over]
      assert_in_delta 2500.0 * 12, f[:income_forecast_12m].to_f, 0.01
      assert_in_delta 2500.0, f[:avg_monthly_income_forecast].to_f, 0.01
      assert_in_delta 2500.0 * 12 - 800.0 * 12, f[:balance_12m].to_f, 0.01
    end
  end

  test "master dated inside the forecast window counts as a recurrence, not as average" do
    travel_to Date.new(2026, 6, 15) do
      (0..11).each { |i| op(sign: "+", amount: 1000, type: @type_in, date: Date.new(2026, 6, 10) - i.months) }
      master = op(sign: "-", amount: 800, type: @type_rent, date: Date.new(2026, 6, 1))
      make_recurring(master)
      future = op(sign: "-", amount: 200, type: @type_food, date: Date.new(2026, 8, 10))
      make_recurring(future, day_of_month: 10)

      f = Operation.forecast_12m(Date.new(2026, 6, 15))
      june = f[:months].first
      august = f[:months][2]
      # master dated in the current month: projected as recurrence, not average
      rent = june[:by_type].find { |t| t[:type_id] == @type_rent.id }
      assert_equal 800.0, rent[:recurrence].to_f
      assert_equal 0.0, rent[:average].to_f
      assert_equal 800.0, june[:total].to_f
      assert_equal 800.0, june[:recurrences].to_f
      # master dated in a future month: same, in that month
      food = august[:by_type].find { |t| t[:type_id] == @type_food.id }
      assert_equal 200.0, food[:recurrence].to_f
      assert_equal 0.0, food[:average].to_f
      # august: rent rule occurrence (800, i=1) + food master itself (200)
      assert_equal 1000.0, august[:total].to_f
      assert_equal 1000.0, august[:recurrences].to_f
      # july: rule occurrence of the rent master (i=1)
      july = f[:months][1]
      assert_equal 800.0, july[:recurrences].to_f
    end
  end

  test "historical average excludes master operations with an active rule (no double count)" do
    travel_to Date.new(2026, 6, 15) do
      (0..11).each { |i| op(sign: "+", amount: 1000, type: @type_in, date: Date.new(2026, 6, 10) - i.months) }
      # master itself is a debit in the window: it must not add to the average on top of the recurrence
      master = op(sign: "-", amount: 800, type: @type_rent, date: Date.new(2026, 5, 1))
      make_recurring(master)

      f = Operation.forecast_12m(Date.new(2026, 6, 15))
      june = f[:months].first
      rent = june[:by_type].find { |t| t[:type_id] == @type_rent.id }
      assert_equal 800.0, rent[:recurrence].to_f
      assert_equal 0.0, rent[:average].to_f
      assert_equal 800.0, june[:total].to_f
    end
  end
end
