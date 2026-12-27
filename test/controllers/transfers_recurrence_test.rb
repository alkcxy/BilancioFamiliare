require "test_helper"

class TransfersRecurrenceTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    Movement.delete_all
    RecurrenceRule.delete_all
    @from = accounts(:one)
    @to = accounts(:two)
    @master = Movement.create!(from_account: @from, to_account: @to, user: @user, amount: 200, date: Date.new(2026, 1, 15), note: "giramento")
    # create the rule directly so no occurrence auto-materializes in setup
    @master.create_recurrence_rule!(rule: {
                                      "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 15, "last_date" => nil
                                    }, active: true)
  end

  test "create with repeat params persists an active rule and the show exposes it" do
    travel_to Date.new(2026, 1, 15) do
      post transfers_path, params: { transfer: {
        from_account_id: @from.id, to_account_id: @to.id, amount: 200, date: "2026-01-15", note: "giramento",
        repeat: "1", interval_repeat: "1", type_repeat: "3", day_of_month_repeat: "15", last_date_repeat: "2026-07-15"
      } }, headers: @headers, as: :json
      assert_response :created
      master = Movement.order(:id).last
      assert master.transfer?
      rule = master.recurrence_rule
      assert rule&.active?
      assert_equal 1, rule.rule["interval"]
      assert_equal 3, rule.rule["type"]
      assert_equal 15, rule.rule["day_of_month"]

      get transfer_path(master), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      assert_equal 1, json["repeat"]
      assert_equal 1, json["interval_repeat"]
      assert_equal "3", json["type_repeat"]
      assert_equal "15", json["day_of_month_repeat"]
      assert_equal "2026-07-15", json["last_date_repeat"]
      assert_equal [], json["suppressed"]
      assert_equal [], json["realized"]
    end
  end

  test "create with repeat and suppressed_dates persists the excluded dates in the rule" do
    travel_to Date.new(2026, 1, 15) do
      post transfers_path, params: { transfer: {
        from_account_id: @from.id, to_account_id: @to.id, amount: 200, date: "2026-01-15", note: "giramento",
        repeat: "1", interval_repeat: "1", type_repeat: "3", day_of_month_repeat: "15",
        last_date_repeat: "2026-07-15", suppressed_dates: ["2026-03-15"]
      } }, headers: @headers, as: :json
      assert_response :created
      assert_equal ["2026-03-15"], Movement.order(:id).last.recurrence_rule.rule["suppressed"]
    end
  end

  test "update with repeat=0 deactivates the rule, update without repeat params leaves it untouched" do
    patch transfer_path(@master), params: { transfer: { note: "nuova nota" } }, headers: @headers, as: :json
    assert_response :success
    assert @master.recurrence_rule.reload.active?

    patch transfer_path(@master), params: { transfer: { repeat: "0" } }, headers: @headers, as: :json
    assert_response :success
    assert_not @master.recurrence_rule.reload.active?

    get transfer_path(@master), headers: @headers, as: :json
    assert_equal 0, JSON.parse(response.body)["repeat"]
  end

  test "POST /transfers/:id/realize creates a real transfer with the same sides" do
    travel_to Date.new(2026, 6, 15) do
      post "/transfers/#{@master.id}/realize.json", params: { date: "2026-08-15" }, headers: @headers, as: :json
      assert_response :created
      json = JSON.parse(response.body)
      child = Movement.find(json["id"])
      assert child.transfer?
      assert_equal @from.id, child.from_account_id
      assert_equal @to.id, child.to_account_id
      assert_equal @master.id, child.source_movement_id
      assert_equal 200.0, child.amount.to_f
      assert_equal "2026-08-15", json["date"]

      get transfer_path(@master), headers: @headers, as: :json
      realized = JSON.parse(response.body)["realized"]
      assert(realized.any? { |r| r["id"] == json["id"] && r["date"] == "2026-08-15" })
    end
  end

  test "realize rejects non-occurrence dates, invalid dates, unknown ids and operation-kind ids" do
    travel_to Date.new(2026, 6, 15) do
      post "/transfers/#{@master.id}/realize.json", params: { date: "2026-08-16" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "date is not a planned occurrence of this transfer", JSON.parse(response.body)["error"]

      post "/transfers/#{@master.id}/realize.json", params: { date: "not-a-date" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "invalid date", JSON.parse(response.body)["error"]

      post "/transfers/999999/realize.json", params: { date: "2026-08-15" }, headers: @headers, as: :json
      assert_response :not_found

      op = Movement.create!(type: types(:one), to_account: @to, user: @user, amount: 10, date: Date.new(2026, 1, 15))
      op.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "day_of_month" => 15, "last_date" => nil }, active: true)
      post "/transfers/#{op.id}/realize.json", params: { date: "2026-08-15" }, headers: @headers, as: :json
      assert_response :not_found

      post "/operations/#{@master.id}/suppress.json", params: { date: "2026-08-15" }, headers: @headers, as: :json
      assert_response :not_found
    end
  end

  test "suppress/unsuppress work on transfers, are idempotent and require an active rule" do
    travel_to Date.new(2026, 6, 15) do
      post "/transfers/#{@master.id}/suppress.json", params: { date: "2026-08-15" }, headers: @headers, as: :json
      assert_response :success
      post "/transfers/#{@master.id}/suppress.json", params: { date: "2026-08-15" }, headers: @headers, as: :json
      assert_response :success
      assert_equal 1, JSON.parse(response.body)["suppressed"].count("2026-08-15")
      assert_equal 1, @master.recurrence_rule.reload.rule["suppressed"].count("2026-08-15")

      post "/transfers/#{@master.id}/unsuppress.json", params: { date: "2026-09-15" }, headers: @headers, as: :json
      assert_response :success
      assert_equal ["2026-08-15"], JSON.parse(response.body)["suppressed"]

      post "/transfers/#{@master.id}/unsuppress.json", params: { date: "2026-08-15" }, headers: @headers, as: :json
      assert_response :success
      assert_equal [], JSON.parse(response.body)["suppressed"]

      @master.recurrence_rule.update!(active: false)
      post "/transfers/#{@master.id}/suppress.json", params: { date: "2026-08-15" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "no active recurrence rule", JSON.parse(response.body)["error"]
    end
  end

  test "due occurrences materialize as real transfers when the calendar is read, idempotently" do
    travel_to Date.new(2026, 6, 15) do
      get calendar_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      assert_response :success
      realized = Movement.where(source_movement_id: @master.id)
      assert_equal %w[2026-02-15 2026-03-15 2026-04-15 2026-05-15 2026-06-15], realized.map { |m| m.date.iso8601 }.sort
      assert(realized.all?(&:transfer?))
      assert_equal [@from.id], realized.map(&:from_account_id).uniq
      assert_equal [@to.id], realized.map(&:to_account_id).uniq

      get calendar_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      assert_equal 5, Movement.where(source_movement_id: @master.id).count
    end
  end

  test "planned occurrences of a transfer master never leak into the operations calendar" do
    travel_to Date.new(2026, 6, 15) do
      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      assert_response :success
      assert_empty(JSON.parse(response.body).select { |o| o["planned"] == true })

      op = Movement.create!(type: types(:one), to_account: @to, user: @user, amount: 10, date: Date.new(2026, 1, 15))
      op.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "day_of_month" => 15, "last_date" => nil }, active: true)
      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      planned = JSON.parse(response.body).select { |o| o["planned"] == true }
      assert_equal 1, planned.size
      assert_equal op.id, planned.first["master_id"]
      assert_equal "2026-08-15", planned.first["date"]
    end
  end

  test "realize requires auth and the transfers:create scope for API tokens" do
    post "/transfers/#{@master.id}/realize.json", params: { date: "2026-08-15" }, as: :json
    assert_response :unauthorized

    _r, create_token = ApiToken.create_with_token!(@user, name: "c", scopes: ["transfers:create"])
    _r, read_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["transfers:read"])

    post "/transfers/#{@master.id}/realize.json", params: { date: "2026-08-15" }, headers: { authorization: "Bearer #{read_token}" }, as: :json
    assert_response :forbidden

    post "/transfers/#{@master.id}/realize.json", params: { date: "2026-08-15" }, headers: { authorization: "Bearer #{create_token}" }, as: :json
    assert_response :created
  end

  test "suppress and unsuppress require auth and the transfers:update scope for API tokens" do
    post "/transfers/#{@master.id}/suppress.json", params: { date: "2026-08-15" }, as: :json
    assert_response :unauthorized

    _r, update_token = ApiToken.create_with_token!(@user, name: "u", scopes: ["transfers:update"])
    _r, read_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["transfers:read"])

    post "/transfers/#{@master.id}/suppress.json", params: { date: "2026-08-15" }, headers: { authorization: "Bearer #{read_token}" }, as: :json
    assert_response :forbidden

    post "/transfers/#{@master.id}/suppress.json", params: { date: "2026-08-15" }, headers: { authorization: "Bearer #{update_token}" }, as: :json
    assert_response :success

    post "/transfers/#{@master.id}/unsuppress.json", params: { date: "2026-08-15" }, headers: { authorization: "Bearer #{read_token}" }, as: :json
    assert_response :forbidden

    post "/transfers/#{@master.id}/unsuppress.json", params: { date: "2026-08-15" }, headers: { authorization: "Bearer #{update_token}" }, as: :json
    assert_response :success
  end

  test "POST realize applies the rule amount override and leaves the master untouched" do
    @master.recurrence_rule.update!(rule: @master.recurrence_rule.rule.merge("amount" => 33.3))
    travel_to Date.new(2026, 6, 15) do
      post "/transfers/#{@master.id}/realize.json", params: { date: "2026-08-15" }, headers: @headers, as: :json
      assert_response :created
      json = JSON.parse(response.body)
      child = Movement.find(json["id"])
      assert_equal 33.3, child.amount.to_f
      assert_equal 33.3, json["amount"].to_f
      assert_equal 200, @master.reload.amount, "the master keeps its own amount"
    end
  end
end
