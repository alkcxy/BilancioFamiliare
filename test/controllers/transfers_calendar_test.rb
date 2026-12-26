require "test_helper"

class TransfersCalendarTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    Movement.delete_all
    RecurrenceRule.delete_all
    @from = accounts(:one)
    @to = accounts(:two)
  end

  def create_transfer(date, amount: 100, note: "giroconto")
    Movement.create!(from_account: @from, to_account: @to, user: @user, amount: amount, date: date, note: note)
  end

  def create_recurring_master
    master = create_transfer(Date.new(2026, 1, 15), amount: 200, note: "ricorrente")
    master.create_recurrence_rule!(rule: {
                                     "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 15, "last_date" => nil
                                   }, active: true)
    master
  end

  test "calendar month lists the realized transfers of the month only" do
    create_transfer(Date.new(2026, 3, 5), amount: 100, note: "a")
    create_transfer(Date.new(2026, 3, 20), amount: 50, note: "b")
    create_transfer(Date.new(2026, 4, 1), amount: 70, note: "c")

    get "/transfers/calendar/2026/3.json", headers: @headers, as: :json
    assert_response :success
    rows = JSON.parse(response.body)
    assert_equal 2, rows.size
    assert_equal %w[2026-03-05 2026-03-20], rows.map { |r| r["date"] }.sort
    row = rows.find { |r| r["note"] == "a" }
    assert_instance_of Float, row["amount"]
    assert_equal 100.0, row["amount"]
    assert_equal @from.id, row["from_account"]["id"]
    assert_equal @to.id, row["to_account"]["id"]
    assert_nil row["planned"]
  end

  test "calendar month with an invalid month returns an empty array" do
    get "/transfers/calendar/2026/13.json", headers: @headers, as: :json
    assert_response :success
    assert_equal [], JSON.parse(response.body)
  end

  test "calendar rows expose the category name when the transfer has one" do
    categorized = Movement.create!(from_account: @from, to_account: @to, type: types(:one), user: @user,
                                   amount: 100, date: Date.new(2026, 3, 5), note: "categorizzato")
    get "/transfers/calendar/2026/3.json", headers: @headers, as: :json
    assert_response :success
    row = JSON.parse(response.body).find { |r| r["id"] == categorized.id }
    assert_equal types(:one).name, row["type"]["name"]
  end

  test "future month lists the planned occurrences of a recurring transfer, flagged planned" do
    master = create_recurring_master
    travel_to Date.new(2026, 6, 15) do
      get "/transfers/calendar/2026/8.json", headers: @headers, as: :json
      assert_response :success
      rows = JSON.parse(response.body)
      planned = rows.select { |r| r["planned"] == true }
      assert_equal 1, planned.size
      assert_equal "2026-08-15", planned.first["date"]
      assert_equal master.id, planned.first["master_id"]
      assert_nil planned.first["id"]
      assert_equal 200.0, planned.first["amount"].to_f
      assert_equal @from.id, planned.first["from_account"]["id"]
    end
  end

  test "due occurrences materialize as real rows when the calendar is read" do
    master = create_recurring_master
    travel_to Date.new(2026, 6, 15) do
      get "/transfers/calendar/2026/6.json", headers: @headers, as: :json
      assert_response :success
      rows = JSON.parse(response.body)
      june = rows.select { |r| r["date"] == "2026-06-15" }
      assert_equal 1, june.size
      assert_nil june.first["planned"]
      assert_equal master.id, Movement.find(june.first["id"]).source_movement_id
      # the current month lists no planned rows
      assert_empty(rows.select { |r| r["planned"] == true })
    end
  end

  test "past months list no planned occurrences" do
    create_recurring_master
    travel_to Date.new(2026, 6, 15) do
      get "/transfers/calendar/2026/3.json", headers: @headers, as: :json
      assert_response :success
      assert_empty(JSON.parse(response.body).select { |r| r["planned"] == true })
    end
  end

  test "calendar year lists realized transfers plus planned occurrences in a future year" do
    master = create_recurring_master
    create_transfer(Date.new(2026, 2, 10), amount: 30, note: "una tantum")
    travel_to Date.new(2026, 6, 15) do
      get "/transfers/calendar/year/2026.json", headers: @headers, as: :json
      assert_response :success
      rows = JSON.parse(response.body)
      assert(rows.any? { |r| r["note"] == "una tantum" && r["planned"].nil? })
      # 2026 is the current year: no planned rows
      assert_empty(rows.select { |r| r["planned"] == true })

      get "/transfers/calendar/year/2027.json", headers: @headers, as: :json
      assert_response :success
      planned = JSON.parse(response.body).select { |r| r["planned"] == true }
      assert(planned.size > 1)
      assert(planned.all? { |r| r["master_id"] == master.id })
      assert_equal "2027-01-15", planned.map { |r| r["date"] }.min
    end
  end

  test "planned occurrences of operation masters never appear in the transfers calendar" do
    op = Movement.create!(type: types(:one), to_account: @to, user: @user, amount: 10, date: Date.new(2026, 1, 15))
    op.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "day_of_month" => 15, "last_date" => nil }, active: true)
    travel_to Date.new(2026, 6, 15) do
      get "/transfers/calendar/2026/8.json", headers: @headers, as: :json
      assert_response :success
      assert_equal [], JSON.parse(response.body)
    end
  end

  test "calendar requires auth and the transfers:read scope for API tokens" do
    create_transfer(Date.new(2026, 3, 5))
    get "/transfers/calendar/2026/3.json", as: :json
    assert_response :unauthorized

    _r, read_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["transfers:read"])
    _r, create_token = ApiToken.create_with_token!(@user, name: "c", scopes: ["transfers:create"])

    get "/transfers/calendar/2026/3.json", headers: { authorization: "Bearer #{create_token}" }, as: :json
    assert_response :forbidden

    get "/transfers/calendar/2026/3.json", headers: { authorization: "Bearer #{read_token}" }, as: :json
    assert_response :success
    assert_equal 1, JSON.parse(response.body).size
  end

  test "calendar year requires auth and the transfers:read scope for API tokens" do
    create_transfer(Date.new(2026, 3, 5))
    get "/transfers/calendar/year/2026.json", as: :json
    assert_response :unauthorized

    _r, read_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["transfers:read"])
    _r, create_token = ApiToken.create_with_token!(@user, name: "c", scopes: ["transfers:create"])

    get "/transfers/calendar/year/2026.json", headers: { authorization: "Bearer #{create_token}" }, as: :json
    assert_response :forbidden

    get "/transfers/calendar/year/2026.json", headers: { authorization: "Bearer #{read_token}" }, as: :json
    assert_response :success
    assert_equal 1, JSON.parse(response.body).size
  end

  test "calendar entries carry the cash direction computed by the backend" do
    broker = Account.create!(name: "Broker", kind: "investment", opening_date: Date.new(2020, 1, 1), opening_balance: 0)
    create_transfer(Date.new(2026, 3, 5))
    Movement.create!(from_account: @from, to_account: broker, user: @user, amount: 50, date: Date.new(2026, 3, 6), note: "investimento")

    get "/transfers/calendar/2026/3.json", headers: @headers, as: :json
    json = JSON.parse(response.body)
    assert_equal "internal", json.find { |t| t["note"] == "giroconto" }["direction"]
    assert_equal "invested", json.find { |t| t["note"] == "investimento" }["direction"]
  end

  test "calendar entries carry the net signed amount by cash direction" do
    broker = Account.create!(name: "Broker", kind: "investment", opening_date: Date.new(2020, 1, 1), opening_balance: 0)
    cost = Movement.create!(from_account: @from, to_account: broker, user: @user, amount: 100, date: Date.new(2026, 3, 5))
    income = Movement.create!(from_account: broker, to_account: @from, user: @user, amount: 40, date: Date.new(2026, 3, 6))
    internal = create_transfer(Date.new(2026, 3, 7), amount: 70)

    get "/transfers/calendar/2026/3.json", headers: @headers, as: :json
    assert_response :success
    rows = JSON.parse(response.body).index_by { |r| r["id"] }
    assert_equal 100.0, rows[cost.id]["signed_amount"].to_f
    assert_equal "invested", rows[cost.id]["direction"]
    assert_equal(-40.0, rows[income.id]["signed_amount"].to_f)
    assert_equal "disinvested", rows[income.id]["direction"]
    assert_equal 0.0, rows[internal.id]["signed_amount"].to_f
    assert_equal "internal", rows[internal.id]["direction"]
  end
end

class TransfersPlannedRuleIdTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    Movement.delete_all
    RecurrenceRule.delete_all
    @master = Movement.create!(from_account: accounts(:one), to_account: accounts(:two), user: @user, amount: 200, date: Date.new(2026, 1, 15))
    @rule = @master.create_recurrence_rule!(rule: {
                                              "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 15, "last_date" => nil
                                            }, active: true)
  end

  test "calendar planned rows carry the rule id for the recurrence edit link" do
    travel_to Date.new(2026, 6, 15) do
      get calendar_month_transfers_path(year: 2026, month: 8), headers: @headers, as: :json
      assert_response :success
      planned = JSON.parse(response.body).select { |t| t["planned"] == true }
      assert_equal 1, planned.size
      assert_equal @master.id, planned.first["master_id"]
      assert_equal @rule.id, planned.first["rule_id"]
    end
  end
end
