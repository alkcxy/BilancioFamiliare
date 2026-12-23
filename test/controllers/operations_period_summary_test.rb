require "test_helper"

class OperationsPeriodSummaryTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  # Maps the legacy operation form (sign + account) onto the movement sides:
  # "-" exits from_account, "+" enters to_account.
  def create_op(sign:, amount:, type:, date:, user: @user, account: accounts(:one))
    if sign == "-"
      Movement.create!(from_account: account, to_account: nil, amount: amount, type_id: type.id, user_id: user.id, date: date)
    else
      Movement.create!(from_account: nil, to_account: account, amount: amount, type_id: type.id, user_id: user.id, date: date)
    end
  end

  test "month summary: net spending vs trailing 12m income, by_type per leaf type" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      type_a = Type.create!(name: "Spesa A")
      type_b = Type.create!(name: "Spesa B")
      # 12 monthly incomes jul 2025 .. jun 2026 (june already booked)
      (0..11).each do |i|
        create_op(sign: "+", amount: 1200, type: type_in, date: Date.new(2026, 6, 15) - i.months)
      end
      create_op(sign: "-", amount: 300, type: type_a, date: Date.new(2026, 6, 10))
      create_op(sign: "-", amount: 200, type: type_b, date: Date.new(2026, 6, 11))
      create_op(sign: "+", amount: 50, type: type_a, date: Date.new(2026, 6, 12)) # refund

      get period_summary_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)

      assert_equal 2026, json["year"]
      assert_equal 6, json["month"]
      assert_equal false, json["consolidated"]

      spending = json["spending"]
      assert_equal 1200.0, spending["income_ref"].to_f
      assert_equal 450.0, spending["total_spending"].to_f # 300 + 200 - 50
      assert_equal false, spending["over"]
      assert_equal 2, spending["by_type"].size
      a = spending["by_type"].find { |b| b["type_id"] == type_a.id }
      assert_equal "Spesa A", a["name"]
      assert_equal 250.0, a["amount"].to_f

      limits = json["limits"]
      assert_equal 1200.0, limits["income_ref"].to_f
    end
  end

  test "month summary: income_ref ends last month when the current month has no income yet" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      type_a = Type.create!(name: "Spesa A")
      # incomes jun 2025 .. may 2026, nothing in jun 2026
      (0..11).each do |i|
        create_op(sign: "+", amount: 1000, type: type_in, date: Date.new(2026, 6, 15) - (i + 1).months)
      end
      create_op(sign: "-", amount: 1200, type: type_a, date: Date.new(2026, 6, 3))

      get period_summary_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      json = JSON.parse(response.body)
      assert_equal 1000.0, json["spending"]["income_ref"].to_f
      assert_equal true, json["spending"]["over"] # 1200 > 1000
    end
  end

  test "consolidated year summary: spending vs total year income, limits vs average monthly income" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      type_a = Type.create!(name: "Spesa A", spending_roof: 300)
      (1..12).each do |m|
        create_op(sign: "+", amount: 1200, type: type_in, date: Date.new(2025, m, 10))
      end
      create_op(sign: "-", amount: 9000, type: type_a, date: Date.new(2025, 3, 10))
      create_op(sign: "+", amount: 2400, type: type_in, date: Date.new(2026, 6, 1))

      get period_summary_year_operations_path(year: 2025), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)

      assert_equal 2025, json["year"]
      assert_nil json["month"]
      assert_equal true, json["consolidated"]

      spending = json["spending"]
      assert_equal 14_400.0, spending["income_ref"].to_f # total income of 2025, not the monthly average
      assert_equal 9000.0, spending["total_spending"].to_f
      assert_equal false, spending["over"]

      limits = json["limits"]
      assert_equal 1200.0, limits["income_ref"].to_f # 14400 / 12
      assert_equal 300.0, limits["total_limit"].to_f
      ids = limits["by_type"].map { |b| b["type_id"] }
      assert_includes ids, type_a.id
    end
  end

  test "future year: zero spending, limits still count active types, consolidated false" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      t_on = Type.create!(name: "On", spending_roof: 500)
      t_off = Type.create!(name: "Off", spending_roof: 100)
      t_off.update_column(:disabled, true)
      (0..11).each do |i|
        create_op(sign: "+", amount: 1200, type: type_in, date: Date.new(2026, 6, 15) - i.months)
      end

      get period_summary_year_operations_path(year: 2027), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)

      assert_equal 2027, json["year"]
      assert_equal false, json["consolidated"]
      assert_equal 0.0, json["spending"]["total_spending"].to_f
      assert_equal [], json["spending"]["by_type"]
      assert_equal 0.0, json["spending"]["income_ref"].to_f # total income of 2027

      limits = json["limits"]
      assert_equal 1200.0, limits["income_ref"].to_f # trailing 12m average
      assert_equal 500.0, limits["total_limit"].to_f
      ids = limits["by_type"].map { |b| b["type_id"] }
      assert_includes ids, t_on.id
      refute_includes ids, t_off.id # disabled never counts
    end
  end

  test "limits honor mid-year spending_limit entries (same rule as monthly_limit_avg_for_year)" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      t = Type.create!(name: "Limit", spending_roof: 100)
      t.update_column(:spending_limit, { "1" => { "year" => 2026, "month" => 7, "amount" => 400 } })
      (0..11).each do |i|
        create_op(sign: "+", amount: 1200, type: type_in, date: Date.new(2026, 6, 15) - i.months)
      end

      get period_summary_year_operations_path(year: 2026), headers: @headers, as: :json
      json = JSON.parse(response.body)
      # jan-jun: 100, jul-dec: 400 => (6*100 + 6*400) / 12 = 250
      assert_equal 250.0, json["limits"]["total_limit"].to_f
    end
  end

  test "returns 422 for out-of-range year or month, no route for malformed path segments" do
    get period_summary_year_operations_path(year: 1999), headers: @headers, as: :json
    assert_response :unprocessable_content
    get period_summary_month_operations_path(year: 2026, month: 13), headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_raises(ActionController::RoutingError) { get "/operations/period_summary/2026abc.json", headers: @headers, as: :json }
    assert_raises(ActionController::RoutingError) { get "/operations/period_summary/2026/3x.json", headers: @headers, as: :json }
  end

  test "returns 401 without auth token" do
    get period_summary_year_operations_path(year: 2026), as: :json
    assert_response :unauthorized
  end
end

class OperationsPeriodSummaryCardsTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  # Maps the legacy operation form (sign + account) onto the movement sides:
  # "-" exits from_account, "+" enters to_account.
  def create_op(sign:, amount:, type:, date:, user: @user, account: accounts(:one))
    if sign == "-"
      Movement.create!(from_account: account, to_account: nil, amount: amount, type_id: type.id, user_id: user.id, date: date)
    else
      Movement.create!(from_account: nil, to_account: account, amount: amount, type_id: type.id, user_id: user.id, date: date)
    end
  end

  test "savings for the year: spending grouped by master type against the yearly limit" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      master = Type.create!(name: "Casa", spending_roof: 300)
      child = Type.create!(name: "Affitto", master_type_id: master.id)
      Type.create!(name: "Stipendio")
      create_op(sign: "-", amount: 1000, type: child, date: Date.new(2026, 3, 10))
      create_op(sign: "-", amount: 500, type: child, date: Date.new(2026, 5, 10))

      get period_summary_year_operations_path(year: 2026), headers: @headers, as: :json
      savings = JSON.parse(response.body)["savings"]
      assert_equal 3600.0, savings["total_limit"].to_f # 12 * 300
      assert_equal 1500.0, savings["total_spent"].to_f
      assert_equal 2100.0, savings["variance"].to_f
      assert_equal false, savings["over"]
      row = savings["rows"].find { |r| r["type_id"] == master.id }
      assert_equal "Casa", row["name"]
      assert_equal 3600.0, row["limit"].to_f
      assert_equal 1500.0, row["spent"].to_f
      assert_equal 2100.0, row["saved"].to_f
    end
  end

  test "savings for the month uses the effective monthly limit" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t = Type.create!(name: "Auto", spending_roof: 100)
      t.update_column(:spending_limit, { "1" => { "year" => 2026, "month" => 7, "amount" => 400 } })
      create_op(sign: "-", amount: 250, type: t, date: Date.new(2026, 6, 10))

      get period_summary_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      savings = JSON.parse(response.body)["savings"]
      assert_equal 100.0, savings["total_limit"].to_f # june still uses the plain roof
      assert_equal 250.0, savings["total_spent"].to_f
      assert_equal true, savings["over"]
      assert_equal(-150.0, savings["variance"].to_f)
    end
  end

  test "spending_top: month entries vs monthly roof, year entries vs yearly roof, no-roof list" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t_a = Type.create!(name: "Spesa A", spending_roof: 100)
      t_b = Type.create!(name: "Spesa B") # no roof
      create_op(sign: "-", amount: 300, type: t_a, date: Date.new(2026, 6, 10))
      create_op(sign: "-", amount: 50, type: t_b, date: Date.new(2026, 6, 11))
      create_op(sign: "-", amount: 100, type: t_a, date: Date.new(2026, 1, 10))
      create_op(sign: "+", amount: 5000, type: Type.create!(name: "Stipendio"), date: Date.new(2026, 6, 1))

      get period_summary_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      top = JSON.parse(response.body)["spending_top"]

      month = top["month"]
      a = month["top_absolute"].find { |e| e["type_id"] == t_a.id }
      assert_equal 300.0, a["total"].to_f
      assert_in_delta 400.0 / 12, a["year_avg"].to_f, 0.01 # 400 spent in 2026 / 12
      assert_equal 100.0, a["base"].to_f
      assert_equal 200.0, a["over_amount"].to_f
      assert_in_delta 200.0, a["over_pct"].to_f, 0.01
      assert(month["top_absolute"].any? { |e| e["type_id"] == t_b.id })

      year = top["year"]
      ya = year["top_absolute"].find { |e| e["type_id"] == t_a.id }
      assert_equal 400.0, ya["total"].to_f
      assert_equal 1200.0, ya["base"].to_f # 12 * 100
      assert_nil ya["over_amount"] # 400 < 1200: under the yearly roof, no overage

      assert_equal([t_b.id], top["year_no_roof"].map { |e| e["type_id"] })
      assert_equal([t_a.id], top["year_with_roof"].map { |e| e["type_id"] })
    end
  end

  test "spending_top is null for the month section of a year-only summary" do
    travel_to Date.new(2026, 6, 15) do
      get period_summary_year_operations_path(year: 2026), headers: @headers, as: :json
      top = JSON.parse(response.body)["spending_top"]
      assert_nil top["month"]
      assert top["year"].key?("top_absolute")
    end
  end
end

class OperationsPeriodSummaryIncomeByUserTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  # Maps the legacy operation form (sign + account) onto the movement sides:
  # "-" exits from_account, "+" enters to_account.
  def create_op(sign:, amount:, type:, date:, user: @user, account: accounts(:one))
    if sign == "-"
      Movement.create!(from_account: account, to_account: nil, amount: amount, type_id: type.id, user_id: user.id, date: date)
    else
      Movement.create!(from_account: nil, to_account: account, amount: amount, type_id: type.id, user_id: user.id, date: date)
    end
  end

  test "year summary income_by_user: aggregates income ops per user, amount desc, ignores non-income types, debit sign and other years" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      u1 = users(:one)
      u2 = users(:two)
      t_in = Type.create!(name: "Stipendio", income: true)
      t_other = Type.create!(name: "Altro")
      create_op(sign: "+", amount: 1000, type: t_in, date: Date.new(2026, 6, 1), user: u1)
      create_op(sign: "+", amount: 3000, type: t_in, date: Date.new(2026, 6, 2), user: u2)
      create_op(sign: "+", amount: 500, type: t_in, date: Date.new(2026, 5, 2), user: u2)
      create_op(sign: "+", amount: 9999, type: t_other, date: Date.new(2026, 6, 2), user: u2) # non-income type
      create_op(sign: "-", amount: 999, type: t_in, date: Date.new(2026, 6, 3), user: u1) # debit
      create_op(sign: "+", amount: 7000, type: t_in, date: Date.new(2025, 6, 3), user: u1) # other year

      get period_summary_year_operations_path(year: 2026), headers: @headers, as: :json
      assert_response :success
      by_user = JSON.parse(response.body)["income_by_user"]
      assert_equal 2, by_user.size
      assert_equal u2.id, by_user[0]["user_id"]
      assert_equal u2.name, by_user[0]["name"]
      assert_equal 3500.0, by_user[0]["amount"]
      assert_equal u1.id, by_user[1]["user_id"]
      assert_equal u1.name, by_user[1]["name"]
      assert_equal 1000.0, by_user[1]["amount"]
    end
  end

  test "year summary income_by_user: past year populated, year without income returns []" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t_in = Type.create!(name: "Stipendio", income: true)
      create_op(sign: "+", amount: 2400, type: t_in, date: Date.new(2025, 3, 10))

      get period_summary_year_operations_path(year: 2025), headers: @headers, as: :json
      assert_response :success
      by_user = JSON.parse(response.body)["income_by_user"]
      assert_equal 1, by_user.size
      assert_equal 2400.0, by_user[0]["amount"]

      get period_summary_year_operations_path(year: 2027), headers: @headers, as: :json
      assert_response :success
      assert_equal [], JSON.parse(response.body)["income_by_user"]
    end
  end

  test "year summary income_by_user: year with no operations at all returns []" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      get period_summary_year_operations_path(year: 2026), headers: @headers, as: :json
      assert_response :success
      assert_equal [], JSON.parse(response.body)["income_by_user"]
    end
  end

  test "year summary income_by_user: user without a name is serialized with name null" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t_in = Type.create!(name: "Stipendio", income: true)
      create_op(sign: "+", amount: 1200, type: t_in, date: Date.new(2026, 6, 1))
      nameless = Struct.new(:id, :name).new(@user.id, nil)
      original_where = User.method(:where)
      User.stub(:where, lambda { |*args, **kwargs|
        opts = args.first.is_a?(Hash) ? args.first : kwargs
        if opts.key?(:id)
          [nameless]
        else
          original_where.call(*args, **kwargs)
        end
      }) do
        get period_summary_year_operations_path(year: 2026), headers: @headers, as: :json
      end
      assert_response :success
      by_user = JSON.parse(response.body)["income_by_user"]
      assert_equal 1, by_user.size
      assert_equal @user.id, by_user[0]["user_id"]
      assert_nil by_user[0]["name"]
      assert_equal 1200.0, by_user[0]["amount"]
    end
  end

  test "year summary income_by_user: disabled income types still count historically" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t_in = Type.create!(name: "Stipendio", income: true)
      create_op(sign: "+", amount: 5000, type: t_in, date: Date.new(2026, 6, 12))
      t_in.update_column(:disabled, true)

      get period_summary_year_operations_path(year: 2026), headers: @headers, as: :json
      assert_response :success
      by_user = JSON.parse(response.body)["income_by_user"]
      assert_equal 1, by_user.size
      assert_equal 5000.0, by_user[0]["amount"]
    end
  end

  test "month summary carries income_by_user for the whole year, not just the month" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t_in = Type.create!(name: "Stipendio", income: true)
      create_op(sign: "+", amount: 1200, type: t_in, date: Date.new(2026, 6, 1))
      create_op(sign: "+", amount: 800, type: t_in, date: Date.new(2026, 3, 1))

      get period_summary_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      assert_response :success
      by_user = JSON.parse(response.body)["income_by_user"]
      assert_equal 1, by_user.size
      assert_equal 2000.0, by_user[0]["amount"]
    end
  end

  test "cached period_summary invalidates when an operation changes in that year" do
    Movement.delete_all
    year = Date.current.year
    month = Date.current.month
    type_a = Type.create!(name: "Spesa Cache Zq")
    create_op(sign: "-", amount: 100, type: type_a, date: Date.current)

    get period_summary_month_operations_path(year: year, month: month), headers: @headers, as: :json
    assert_response :success
    before = JSON.parse(response.body)

    create_op(sign: "-", amount: 500, type: type_a, date: Date.current)
    get period_summary_month_operations_path(year: year, month: month), headers: @headers, as: :json
    assert_response :success
    after = JSON.parse(response.body)

    assert_not_equal before, after
  end
end
