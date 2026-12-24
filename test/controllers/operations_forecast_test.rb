require "test_helper"

class OperationsForecastTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  def create_op(sign:, amount:, type:, date:, user: @user)
    if sign == "-"
      Movement.create!(from_account: accounts(:one), to_account: nil, type: type, user: user, amount: amount, date: date)
    else
      Movement.create!(from_account: nil, to_account: accounts(:one), type: type, user: user, amount: amount, date: date)
    end
  end

  test "GET /operations/forecast.json requires auth and returns 12 months with balance vs avg income" do
    get "/operations/forecast.json", as: :json
    assert_response :unauthorized
    assert_equal "application/json", response.media_type

    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      RecurrenceRule.delete_all
      type_in = Type.create!(name: "Stipendio", income: true)
      type_rent = Type.create!(name: "Affitto")
      (0..11).each { |i| create_op(sign: "+", amount: 1200, type: type_in, date: Date.new(2026, 6, 10) - i.months) }
      master = create_op(sign: "-", amount: 800, type: type_rent, date: Date.new(2026, 1, 1))
      master.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 1, "last_date" => nil },
                                     active: true)

      get "/operations/forecast.json", headers: @headers, as: :json
      assert_response :success
      assert_equal "application/json", response.media_type
      json = JSON.parse(response.body)
      assert_equal 12, json["months"].size
      assert_equal 1200.0, json["avg_monthly_income_12m"].to_f
      assert_equal 1200.0, json["avg_monthly_income_forecast"].to_f
      assert_equal 14_400.0, json["income_forecast_12m"].to_f
      june = json["months"].first
      assert_equal 6, june["month"]
      assert_equal 800.0, june["total"].to_f
      assert_equal 1200.0, june["income"].to_f
      assert_equal 1200.0, june["income_averages"].to_f
      assert_equal 0.0, june["income_recurrences"].to_f
      assert_equal 400.0, june["balance"].to_f
      assert_equal false, june["over"]
      assert(june["by_type"].all? { |t| t.key?("name") && t.key?("recurrence") && t.key?("average") })
    end
  end

  test "forecast is allowed for API tokens with operations:read and forbidden without it" do
    _r, read_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["operations:read"])
    _r, no_scope_token = ApiToken.create_with_token!(@user, name: "n", scopes: ["types:read"])

    get "/operations/forecast.json", headers: { authorization: "Bearer #{read_token}" }, as: :json
    assert_response :success

    get "/operations/forecast.json", headers: { authorization: "Bearer #{no_scope_token}" }, as: :json
    assert_response :forbidden
    assert_equal "application/json", response.media_type
  end

  test "future year calendar includes planned occurrences flagged, current year does not" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      RecurrenceRule.delete_all
      type_a = Type.create!(name: "Affitto")
      master = create_op(sign: "-", amount: 800, type: type_a, date: Date.new(2026, 1, 1))
      master.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 1, "last_date" => nil },
                                     active: true)

      get calendar_year_operations_path(year: 2027), headers: @headers, as: :json
      assert_response :success
      planned = JSON.parse(response.body).select { |o| o["planned"] == true }
      assert_equal 12, planned.size
      assert(planned.all? { |o| o["master_id"] == master.id && o["amount"].to_f == 800.0 })
      assert_equal "2027-01-01", planned.map { |o| o["date"] }.min

      get calendar_year_operations_path(year: 2026), headers: @headers, as: :json
      assert_response :success
      assert_empty(JSON.parse(response.body).select { |o| o["planned"] == true })
    end
  end

  test "calendar_month with an out-of-range month returns an empty list instead of 500" do
    travel_to Date.new(2026, 6, 15) do
      get calendar_month_operations_path(year: 2026, month: 13), headers: @headers, as: :json
      assert_response :success
      assert_equal [], JSON.parse(response.body)
    end
  end

  test "future month calendar includes planned occurrences flagged, past month does not" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      RecurrenceRule.delete_all
      type_a = Type.create!(name: "Affitto")
      master = create_op(sign: "-", amount: 800, type: type_a, date: Date.new(2026, 1, 1))
      master.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 1, "last_date" => nil },
                                     active: true)

      get calendar_month_operations_path(year: 2027, month: 3), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      planned = json.select { |o| o["planned"] == true }
      assert_equal 1, planned.size
      assert_equal "2027-03-01", planned.first["date"]
      assert_nil planned.first["id"]
      assert_equal master.id, planned.first["master_id"]
      assert_equal 800.0, planned.first["amount"].to_f

      get calendar_month_operations_path(year: 2026, month: 5), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      assert_empty(json.select { |o| o["planned"] == true })
    end
  end

  test "future month period_summary includes planned in totals, past month stays real-only" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      RecurrenceRule.delete_all
      type_in = Type.create!(name: "Stipendio", income: true)
      type_a = Type.create!(name: "Affitto")
      (0..11).each { |i| create_op(sign: "+", amount: 1200, type: type_in, date: Date.new(2026, 6, 10) - i.months) }
      master = create_op(sign: "-", amount: 800, type: type_a, date: Date.new(2026, 6, 1))
      master.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 1, "last_date" => nil },
                                     active: true)

      get period_summary_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      spending = json["spending"]
      assert_equal 800.0, spending["total_spending"].to_f
      assert_equal 800.0, spending["planned_total"].to_f
      assert_equal 1, spending["planned"].size
      assert_equal true, spending["planned"].first["planned"]
      assert_equal master.id, spending["planned"].first["master_id"]
      assert_equal 800.0, spending["planned_by_type"].first["amount"].to_f

      get period_summary_month_operations_path(year: 2026, month: 5), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      assert_equal 0.0, json["spending"]["total_spending"].to_f
      assert_equal 0.0, json["spending"]["planned_total"].to_f
      assert_empty json["spending"]["planned"]
    end
  end

  test "spending_vs_income current_month exposes planned occurrences of the current month without changing totals" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      RecurrenceRule.delete_all
      type_in = Type.create!(name: "Stipendio", income: true)
      type_a = Type.create!(name: "Affitto")
      (0..11).each { |i| create_op(sign: "+", amount: 1200, type: type_in, date: Date.new(2026, 6, 10) - i.months) }
      create_op(sign: "-", amount: 200, type: type_a, date: Date.new(2026, 6, 3))
      master = create_op(sign: "-", amount: 800, type: type_a, date: Date.new(2026, 1, 1))
      master.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 20, "last_date" => nil },
                                     active: true)

      get "/operations/spending_vs_income.json", headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      cm = json["current_month"]
      assert_equal 200.0, cm["total_spending"].to_f
      assert_equal 800.0, cm["planned_total"].to_f
      assert_equal 1, cm["planned"].size
      assert_equal true, cm["planned"].first["planned"]
      assert_equal "2026-06-20", cm["planned"].first["date"]
    end
  end

  test "forecast blends the historical average toward the monthly limit instead of dropping it" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      RecurrenceRule.delete_all
      type_in = Type.create!(name: "Stipendio", income: true)
      type_food = Type.create!(name: "Alimentari", spending_roof: 100)
      (0..11).each do |i|
        create_op(sign: "+", amount: 1200, type: type_in, date: Date.new(2026, 6, 10) - i.months)
        create_op(sign: "-", amount: 200, type: type_food, date: Date.new(2026, 6, 5) - i.months)
      end

      get "/operations/forecast.json", headers: @headers, as: :json
      assert_response :success
      june = JSON.parse(response.body)["months"].first
      food = june["by_type"].find { |e| e["name"] == "Alimentari" }
      # media 200, limite 100, blend 0.5 -> 100 + 0.5 * (200 - 100) = 150
      assert_equal 150.0, food["average"].to_f
      assert_equal 100.0, food["limit"].to_f
      assert_equal 150.0, food["amount"].to_f
    end
  end

  test "forecast keeps the full average when it is below the limit" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      RecurrenceRule.delete_all
      type_in = Type.create!(name: "Stipendio", income: true)
      type_food = Type.create!(name: "Alimentari", spending_roof: 500)
      (0..11).each do |i|
        create_op(sign: "+", amount: 1200, type: type_in, date: Date.new(2026, 6, 10) - i.months)
        create_op(sign: "-", amount: 200, type: type_food, date: Date.new(2026, 6, 5) - i.months)
      end

      get "/operations/forecast.json", headers: @headers, as: :json
      food = JSON.parse(response.body)["months"].first["by_type"].find { |e| e["name"] == "Alimentari" }
      assert_equal 200.0, food["average"].to_f
      assert_equal 200.0, food["amount"].to_f
    end
  end

  test "forecast extras count uncategorized adjustments and investment transfers" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      RecurrenceRule.delete_all
      bank = accounts(:one)
      cash = accounts(:cash)
      invest = Account.create!(name: "Moneyfarm", kind: "investment",
                               opening_date: Date.new(2020, 1, 1), opening_balance: 1000)
      type_in = Type.create!(name: "Stipendio", income: true)
      type_food = Type.create!(name: "Alimentari")
      (0..11).each do |i|
        Movement.create!(from_account: nil, to_account: bank, type: type_in, user: @user,
                         amount: 1200, date: Date.new(2026, 6, 10) - i.months)
      end
      # uncategorized history inside the trailing window
      Movement.create!(from_account: bank, to_account: nil, user: @user, amount: 120, date: Date.new(2026, 6, 3))
      Movement.create!(from_account: nil, to_account: bank, user: @user, amount: 60, date: Date.new(2026, 6, 4))
      Movement.create!(from_account: bank, to_account: invest, user: @user, amount: 300, date: Date.new(2026, 5, 10))
      Movement.create!(from_account: invest, to_account: bank, user: @user, amount: 90, date: Date.new(2026, 4, 10))
      # internal transfer between spendable accounts: never counts
      Movement.create!(from_account: bank, to_account: cash, user: @user, amount: 999, date: Date.new(2026, 3, 10))
      # categorized investment transfer: counts in its type bucket, not in the extras
      Movement.create!(from_account: bank, to_account: invest, type: type_food, user: @user, amount: 500, date: Date.new(2026, 2, 10))
      # orphan adjustment with stored sign
      Movement.create!(from_account: nil, to_account: nil, sign: "-", user: @user, amount: 30, date: Date.new(2026, 1, 15))
      # recurring masters: excluded from the historical average, projected via the rule
      versamento = Movement.create!(from_account: bank, to_account: invest, user: @user, amount: 200, date: Date.new(2026, 6, 1))
      versamento.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "day_of_month" => 1, "last_date" => nil }, active: true)
      aggiustamento = Movement.create!(from_account: bank, to_account: nil, user: @user, amount: 30, date: Date.new(2026, 6, 5))
      aggiustamento.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "day_of_month" => 5, "last_date" => nil }, active: true)

      get "/operations/forecast.json", headers: @headers, as: :json
      assert_response :success
      months = JSON.parse(response.body)["months"]
      june = months.first
      spending = june["extra"]["spending"].index_by { |e| e["key"] }
      income = june["extra"]["income"].index_by { |e| e["key"] }

      # (120 adjustment + 30 orphan) / 12; june recurrence is the master itself
      assert_equal 12.5, spending["adjustments_out"]["average"].to_f
      assert_equal 30.0, spending["adjustments_out"]["recurrence"].to_f
      assert_equal 42.5, spending["adjustments_out"]["amount"].to_f
      assert_equal 25.0, spending["investment_out"]["average"].to_f
      assert_equal 200.0, spending["investment_out"]["recurrence"].to_f
      assert_equal 225.0, spending["investment_out"]["amount"].to_f
      assert_equal 5.0, income["adjustments_in"]["average"].to_f
      assert_equal 0.0, income["adjustments_in"]["recurrence"].to_f
      assert_equal 7.5, income["investment_in"]["average"].to_f
      assert_equal 7.5, income["investment_in"]["amount"].to_f

      # only the four extra buckets exist: no internal, no categorized rows
      keys = (june["extra"]["spending"] + june["extra"]["income"]).map { |e| e["key"] }.sort
      assert_equal %w[adjustments_in adjustments_out investment_in investment_out], keys

      # totals absorb the extras
      by_type_total = june["by_type"].sum { |e| e["amount"].to_f }
      extra_spend = june["extra"]["spending"].sum { |e| e["amount"].to_f }
      assert_equal (by_type_total + extra_spend).round(2), june["total"].to_f
      assert_equal 1212.5, june["income"].to_f
      assert_equal 1212.5, june["income_averages"].to_f
      assert_equal 0.0, june["income_recurrences"].to_f
      assert_equal (june["income"].to_f - june["total"].to_f).round(2), june["balance"].to_f

      # july recurrences come from the planned occurrences of the rules
      july = months[1]
      july_spending = july["extra"]["spending"].index_by { |e| e["key"] }
      assert_equal 30.0, july_spending["adjustments_out"]["recurrence"].to_f
      assert_equal 200.0, july_spending["investment_out"]["recurrence"].to_f
      assert_equal 42.5, july_spending["adjustments_out"]["amount"].to_f
      assert_equal 225.0, july_spending["investment_out"]["amount"].to_f
    end
  end

  test "cached month list invalidates when a recurrence rule changes" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      RecurrenceRule.delete_all
      type_a = Type.create!(name: "Affitto")

      get calendar_month_operations_path(year: 2026, month: 7), headers: @headers, as: :json
      assert_response :success
      assert_empty(JSON.parse(response.body).select { |o| o["planned"] == true })

      master = create_op(sign: "-", amount: 800, type: type_a, date: Date.new(2026, 1, 1))
      master.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 1, "last_date" => nil },
                                     active: true)

      get calendar_month_operations_path(year: 2026, month: 7), headers: @headers, as: :json
      assert_response :success
      planned = JSON.parse(response.body).select { |o| o["planned"] == true }
      assert_equal 1, planned.size
      assert_equal "2026-07-01", planned.first["date"]
    end
  end

  test "forecast buckets follow the null-side precedence on investment accounts" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      RecurrenceRule.delete_all
      invest = Account.create!(name: "Moneyfarm", kind: "investment",
                               opening_date: Date.new(2020, 1, 1), opening_balance: 1000)
      # a categorized income anchors the trailing window on the current month
      type_in = Type.create!(name: "Stipendio", income: true)
      Movement.create!(from_account: nil, to_account: accounts(:one), type: type_in, user: @user,
                       amount: 1200, date: Date.new(2026, 6, 10))
      # uncategorized: money leaving the investment toward null is an exit
      Movement.create!(from_account: invest, to_account: nil, user: @user, amount: 120, date: Date.new(2026, 6, 3))
      # uncategorized: money entering the investment from null is an entrance
      Movement.create!(from_account: nil, to_account: invest, user: @user, amount: 60, date: Date.new(2026, 6, 4))

      get "/operations/forecast.json", headers: @headers, as: :json
      assert_response :success
      june = JSON.parse(response.body)["months"].first
      spending = june["extra"]["spending"].index_by { |e| e["key"] }
      income = june["extra"]["income"].index_by { |e| e["key"] }

      # 120 / 12 in the exit bucket, not among the investment withdrawals
      assert_not_nil spending["adjustments_out"]
      assert_equal 10.0, spending["adjustments_out"]["average"].to_f
      assert_nil spending["investment_out"]
      assert_nil income["investment_in"]
      # 60 / 12 in the entrance bucket
      assert_not_nil income["adjustments_in"]
      assert_equal 5.0, income["adjustments_in"]["average"].to_f
    end
  end
end
