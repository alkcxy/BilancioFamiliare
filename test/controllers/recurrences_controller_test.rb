require "test_helper"

class RecurrencesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    Movement.delete_all
    RecurrenceRule.delete_all
    @type = Type.create!(name: "Affitto")
    @from = accounts(:one)
    @to = accounts(:two)
    @master = Movement.create!(from_account: @from, to_account: nil, type: @type, user: @user, amount: 800, date: Date.new(2026, 1, 1), note: "affitto")
    @rule = @master.create_recurrence_rule!(rule: {
                                              "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 1,
                                              "last_date" => nil, "suppressed" => ["2026-03-01"]
                                            }, active: true)
  end

  test "index requires authentication and materializes nothing" do
    assert_no_difference("Movement.count") do
      get recurrences_path, as: :json
    end
    assert_response :unauthorized
    assert_equal "application/json", response.media_type
  end

  test "index lists active and inactive rules with master data and planned occurrences" do
    travel_to Date.new(2026, 6, 15) do
      inactive_master = Movement.create!(from_account: @from, to_account: @to, user: @user, amount: 200, date: Date.new(2026, 1, 15), note: "giramento")
      inactive_master.create_recurrence_rule!(rule: {
                                                "interval" => 1, "type" => 2, "wday" => 5, "last_date" => "2026-12-31"
                                              }, active: false)

      get recurrences_path, headers: @headers, as: :json
      assert_response :success
      assert_equal "application/json", response.media_type
      rows = JSON.parse(response.body)
      assert_equal 2, rows.size

      active = rows.find { |r| r["id"] == @rule.id }
      assert active["active"]
      assert_equal "operation", active["kind"]
      assert_equal @master.id, active["master"]["id"]
      assert_equal 800.0, active["master"]["amount"].to_f
      assert_equal "affitto", active["master"]["note"]
      assert_equal @type.id, active["master"]["type"]["id"]
      assert_equal @from.id, active["master"]["from_account"]["id"]
      assert_nil active["master"]["to_account"]
      assert_equal "ogni mese il giorno 1", active["summary"]
      assert_equal "2026-07-01", active["next_occurrence"]
      assert_nil active["end_date"]
      assert_equal ["2026-03-01"], active["suppressed"]
      planned = active["planned"].map { |p| p["date"] }
      assert_includes planned, "2026-07-01"
      assert_not_includes planned, "2026-06-01", "past occurrences are not planned"
      assert_not_includes planned, "2026-03-01"
      suppressed_entry = active["planned"].find { |p| p["date"] == "2026-03-01" }
      assert_nil suppressed_entry, "suppressed past dates are not listed"
      july = active["planned"].find { |p| p["date"] == "2026-07-01" }
      assert_equal false, july["suppressed"]

      inactive = rows.find { |r| r["master"]["id"] == inactive_master.id }
      assert_equal false, inactive["active"]
      assert_equal "transfer", inactive["kind"]
      assert_equal "ogni settimana il venerdì", inactive["summary"]
      assert_equal "2026-12-31", inactive["end_date"]
      assert_nil inactive["next_occurrence"]
      assert_empty inactive["planned"]
    end
  end

  test "index lists suppressed future dates in planned with the suppressed flag" do
    travel_to Date.new(2026, 6, 15) do
      @rule.update!(rule: @rule.rule.merge("suppressed" => ["2026-07-01"]))
      get recurrences_path, headers: @headers, as: :json
      row = JSON.parse(response.body).find { |r| r["id"] == @rule.id }
      july = row["planned"].find { |p| p["date"] == "2026-07-01" }
      assert_equal true, july["suppressed"]
      assert_equal "2026-08-01", row["next_occurrence"], "next occurrence skips suppressed dates"
    end
  end

  test "index materializes due occurrences before responding" do
    travel_to Date.new(2026, 6, 15) do
      assert_difference("Movement.count", 4) do
        get recurrences_path, headers: @headers, as: :json
      end
      assert_response :success
      realized = Movement.where(source_movement_id: @master.id).pluck(:date).map(&:iso8601).sort
      assert_equal %w[2026-02-01 2026-04-01 2026-05-01 2026-06-01], realized
    end
  end

  test "index honors the months param and rejects invalid values" do
    travel_to Date.new(2026, 6, 15) do
      get recurrences_path(months: 1), headers: @headers, as: :json
      assert_response :success
      row = JSON.parse(response.body).find { |r| r["id"] == @rule.id }
      assert_equal(%w[2026-07-01], row["planned"].map { |p| p["date"] })

      get recurrences_path(months: 0), headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "application/json", response.media_type
      assert_equal "invalid months", response.parsed_body["error"]
      get recurrences_path(months: "abc"), headers: @headers, as: :json
      assert_response :unprocessable_content
      get recurrences_path(months: 61), headers: @headers, as: :json
      assert_response :unprocessable_content
      get recurrences_path(months: -1), headers: @headers, as: :json
      assert_response :unprocessable_content
      get recurrences_path(months: ["1"]), headers: @headers, as: :json
      assert_response :unprocessable_content
    end
  end

  test "index excludes occurrences already realized as real movements" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/realize.json", params: { date: "2026-07-01" }, headers: @headers, as: :json
      assert_response :created

      get recurrences_path, headers: @headers, as: :json
      assert_response :success
      row = JSON.parse(response.body).find { |r| r["id"] == @rule.id }
      assert_equal "2026-08-01", row["next_occurrence"]
      assert_not_includes row["planned"].map { |p| p["date"] }, "2026-07-01"
    end
  end

  test "index skips rules whose master no longer exists" do
    orphan = RecurrenceRule.create!(operation_id: 999_999, rule: { "interval" => 1, "type" => 1 }, active: true)
    get recurrences_path, headers: @headers, as: :json
    assert_response :success
    assert_not_includes JSON.parse(response.body).map { |r| r["id"] }, orphan.id
  end

  test "deactivate turns the rule inactive without touching realized movements" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/realize.json", params: { date: "2026-07-01" }, headers: @headers, as: :json
      assert_response :created
      realized_id = JSON.parse(response.body)["id"]

      post "/recurrences/#{@rule.id}/deactivate.json", headers: @headers, as: :json
      assert_response :success
      assert_equal false, JSON.parse(response.body)["active"]
      assert_equal false, @rule.reload.active?

      assert Movement.exists?(realized_id), "the realized occurrence stays untouched"
      assert Movement.exists?(@master.id), "the master stays untouched"

      get recurrences_path, headers: @headers, as: :json
      row = JSON.parse(response.body).find { |r| r["id"] == @rule.id }
      assert_equal false, row["active"]
      assert_nil row["next_occurrence"]
      assert_empty row["planned"]

      # the occurrences are no longer materialized on other endpoints either
      assert_no_difference("Movement.count") do
        get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      end
    end
  end

  test "deactivate is 404 for an unknown rule and idempotent on an inactive one" do
    post "/recurrences/999999/deactivate.json", headers: @headers, as: :json
    assert_response :not_found
    assert_equal "application/json", response.media_type
    assert_equal "not found", response.parsed_body["error"]

    @rule.update!(active: false)
    post "/recurrences/#{@rule.id}/deactivate.json", headers: @headers, as: :json
    assert_response :success
    assert_equal false, @rule.reload.active?
  end

  test "deactivate requires authentication" do
    post "/recurrences/#{@rule.id}/deactivate.json", as: :json
    assert_response :unauthorized
    assert @rule.reload.active?
  end

  test "API token needs recurrences:read for index and recurrences:update for deactivate" do
    _r, read_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["recurrences:read"])
    _r, write_token = ApiToken.create_with_token!(@user, name: "w", scopes: ["recurrences:update"])
    _r, other_token = ApiToken.create_with_token!(@user, name: "o", scopes: ["operations:read", "operations:update"])
    read_headers = { authorization: "Bearer #{read_token}" }
    write_headers = { authorization: "Bearer #{write_token}" }
    other_headers = { authorization: "Bearer #{other_token}" }

    get recurrences_path, headers: other_headers, as: :json
    assert_response :forbidden
    get recurrences_path, headers: read_headers, as: :json
    assert_response :success

    post "/recurrences/#{@rule.id}/deactivate.json", headers: other_headers, as: :json
    assert_response :forbidden
    assert @rule.reload.active?
    post "/recurrences/#{@rule.id}/deactivate.json", headers: read_headers, as: :json
    assert_response :forbidden
    post "/recurrences/#{@rule.id}/deactivate.json", headers: write_headers, as: :json
    assert_response :success
    assert_equal false, @rule.reload.active?
  end

  test "recurrences scopes cover masters of both kinds" do
    transfer_master = Movement.create!(from_account: @from, to_account: @to, user: @user, amount: 200, date: Date.new(2026, 1, 15))
    transfer_rule = transfer_master.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "day_of_month" => 15 }, active: true)
    _r, token = ApiToken.create_with_token!(@user, name: "rec", scopes: %w[recurrences:read recurrences:update])
    headers = { authorization: "Bearer #{token}" }

    get recurrences_path, headers: headers, as: :json
    assert_response :success
    row = JSON.parse(response.body).find { |r| r["id"] == transfer_rule.id }
    assert_equal "transfer", row["kind"]
    assert_equal transfer_master.id, row["master"]["id"]

    post "/recurrences/#{transfer_rule.id}/deactivate.json", headers: headers, as: :json
    assert_response :success
    assert_equal false, transfer_rule.reload.active?
  end

  test "index emits the same recurrence group as the movement detail pages" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/realize.json", params: { date: "2026-07-01" }, headers: @headers, as: :json
      assert_response :created
      @rule.update!(rule: @rule.rule.merge("suppressed" => ["2026-08-01"]))

      transfer_master = Movement.create!(from_account: @from, to_account: @to, user: @user, amount: 200, date: Date.new(2026, 1, 15))
      transfer_rule = transfer_master.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "day_of_month" => 15 }, active: true)

      # the index materializes due occurrences first, so both reads see the same state
      get recurrences_path, headers: @headers, as: :json
      assert_response :success
      rows = JSON.parse(response.body)

      get operation_path(@master), headers: @headers, as: :json
      assert_response :success
      operation_row = rows.find { |r| r["id"] == @rule.id }
      assert_equal JSON.parse(response.body)["recurrence"], operation_row["recurrence"],
                   "operation master: the index group must be identical to the detail group"

      get transfer_path(transfer_master), headers: @headers, as: :json
      assert_response :success
      transfer_row = rows.find { |r| r["id"] == transfer_rule.id }
      assert_equal JSON.parse(response.body)["recurrence"], transfer_row["recurrence"],
                   "transfer master: the index group must be identical to the detail group"

      group = operation_row["recurrence"]
      assert_equal @master.id, group["master_id"]
      assert_equal "2026-01-01", group["master_date"]
      assert_equal ["2026-08-01"], group["suppressed"]
      assert(group["siblings"].any? { |s| s["date"] == "2026-07-01" }, "realized occurrences are listed as created")
      planned_dates = group["planned"].map { |p| p["date"] }
      assert_not_includes planned_dates, "2026-07-01", "realized dates are not planned"
      assert_not_includes planned_dates, "2026-08-01", "suppressed dates are not planned"
    end
  end

  test "index emits no recurrence group for inactive rules, like the master detail" do
    @rule.update!(active: false)
    get operation_path(@master), headers: @headers, as: :json
    assert_response :success
    assert_nil JSON.parse(response.body)["recurrence"]

    get recurrences_path, headers: @headers, as: :json
    assert_response :success
    row = JSON.parse(response.body).find { |r| r["id"] == @rule.id }
    assert_nil row["recurrence"]
  end

  test "update changes the rule parameters keeping the suppressed dates and reactivating" do
    travel_to Date.new(2026, 6, 15) do
      @rule.update!(active: false)
      patch "/recurrences/#{@rule.id}.json", params: {
        repeat: 1, interval: 2, type: 3, day_of_month: 10, last_date: "2027-01-01"
      }, headers: @headers, as: :json
      assert_response :success
      assert_equal "application/json", response.media_type

      @rule.reload
      assert @rule.active?
      assert_equal 2, @rule.rule["interval"]
      assert_equal 3, @rule.rule["type"]
      assert_equal 10, @rule.rule["day_of_month"]
      assert_equal "2027-01-01", @rule.rule["last_date"]
      assert_equal ["2026-03-01"], @rule.rule["suppressed"], "suppressed dates are preserved"
      assert_nil @rule.rule["week"]
      assert_nil @rule.rule["wday"]
    end
  end

  test "update clears the keys of the previous shape when switching monthly mode" do
    patch "/recurrences/#{@rule.id}.json", params: {
      repeat: 1, interval: 1, type: 3, week: 2, wday: 1, last_date: ""
    }, headers: @headers, as: :json
    assert_response :success
    @rule.reload
    assert_nil @rule.rule["day_of_month"], "the previous day_of_month is cleared"
    assert_equal 2, @rule.rule["week"]
    assert_equal 1, @rule.rule["wday"]
    assert_nil @rule.rule["last_date"]
  end

  test "update with repeat=0 deactivates the rule" do
    patch "/recurrences/#{@rule.id}.json", params: { repeat: 0 }, headers: @headers, as: :json
    assert_response :success
    assert_equal false, @rule.reload.active?
  end

  test "update validates the parameters and leaves the rule untouched on errors" do
    [
      { repeat: 1, interval: 0, type: 1 },
      { repeat: 1, interval: 1, type: 9 },
      { repeat: 1, interval: 1, type: 2 },
      { repeat: 1, interval: 1, type: 2, wday: 7 },
      { repeat: 1, interval: 1, type: 3 },
      { repeat: 1, interval: 1, type: 3, week: 6, wday: 1 },
      { repeat: 1, interval: 1, type: 3, day_of_month: 32 },
      { repeat: 1, interval: 1, type: 1, last_date: "abc" },
      { repeat: 1, interval: "x", type: 1 }
    ].each do |params|
      patch "/recurrences/#{@rule.id}.json", params: params, headers: @headers, as: :json
      assert_response :unprocessable_content, "expected 422 for #{params}"
      assert_equal "application/json", response.media_type
      assert response.parsed_body["error"].present?
    end
    @rule.reload
    assert @rule.active?
    assert_equal 1, @rule.rule["interval"]
    assert_equal 1, @rule.rule["day_of_month"]
  end

  test "update is 404 for an unknown rule and requires authentication" do
    patch "/recurrences/999999.json", params: { repeat: 1, interval: 1, type: 1 }, headers: @headers, as: :json
    assert_response :not_found

    patch "/recurrences/#{@rule.id}.json", params: { repeat: 0 }, as: :json
    assert_response :unauthorized
    assert @rule.reload.active?
  end

  test "update requires the recurrences:update scope" do
    _r, read_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["recurrences:read"])
    _r, write_token = ApiToken.create_with_token!(@user, name: "w", scopes: ["recurrences:update"])

    patch "/recurrences/#{@rule.id}.json", params: { repeat: 0 }, headers: { authorization: "Bearer #{read_token}" }, as: :json
    assert_response :forbidden
    assert @rule.reload.active?

    patch "/recurrences/#{@rule.id}.json", params: { repeat: 1, interval: 3, type: 1 }, headers: { authorization: "Bearer #{write_token}" }, as: :json
    assert_response :success
    assert_equal 3, @rule.reload.rule["interval"]
  end

  test "update sets the amount override for future occurrences, master untouched" do
    travel_to Date.new(2026, 6, 15) do
      patch "/recurrences/#{@rule.id}.json", params: {
        repeat: 1, interval: 1, type: 3, day_of_month: 1, amount: "12.50"
      }, headers: @headers, as: :json
      assert_response :success
      assert_equal "application/json", response.media_type

      assert_equal 12.5, @rule.reload.rule["amount"]
      assert_equal 800, @master.reload.amount, "the master amount is untouched"

      body = JSON.parse(response.body)
      assert_equal 12.5, body["amount_override"]
      assert_equal 12.5, body["effective_amount"]
      assert_equal 800.0, body["master"]["amount"].to_f

      # update materializes due occurrences with the new amount
      realized = Movement.where(source_movement_id: @master.id)
      assert realized.any?
      assert(realized.all? { |m| m.amount == 12.5 })
    end
  end

  test "update with a blank or missing amount clears the override" do
    @rule.update!(rule: @rule.rule.merge("amount" => 12.5))
    patch "/recurrences/#{@rule.id}.json", params: {
      repeat: 1, interval: 1, type: 3, day_of_month: 1, amount: ""
    }, headers: @headers, as: :json
    assert_response :success
    assert_nil @rule.reload.rule["amount"]
    body = JSON.parse(response.body)
    assert_nil body["amount_override"]
    assert_equal 800.0, body["effective_amount"]

    # API clients that omit the param take the same branch: the override is cleared
    @rule.update!(rule: @rule.rule.merge("amount" => 12.5))
    patch "/recurrences/#{@rule.id}.json", params: {
      repeat: 1, interval: 1, type: 3, day_of_month: 1
    }, headers: @headers, as: :json
    assert_response :success
    assert_nil @rule.reload.rule["amount"]
  end

  test "update rejects invalid amounts and leaves the rule untouched" do
    ["abc", "-5", "0"].each do |bad|
      patch "/recurrences/#{@rule.id}.json", params: {
        repeat: 1, interval: 1, type: 3, day_of_month: 1, amount: bad
      }, headers: @headers, as: :json
      assert_response :unprocessable_content, "expected 422 for amount=#{bad}"
      assert_equal "application/json", response.media_type
      assert response.parsed_body["error"].present?
    end
    assert_nil @rule.reload.rule["amount"]
    assert_equal 1, @rule.rule["interval"]
  end

  test "update rejects amounts beyond the column limit and non-finite input" do
    ["1e999", "10000000000000", "9999999999.991"].each do |bad|
      patch "/recurrences/#{@rule.id}.json", params: {
        repeat: 1, interval: 1, type: 3, day_of_month: 1, amount: bad
      }, headers: @headers, as: :json
      assert_response :unprocessable_content, "expected 422 for amount=#{bad}"
      assert_equal "application/json", response.media_type
      assert response.parsed_body["error"].present?
    end
    assert_nil @rule.reload.rule["amount"]
  end

  test "update accepts an amount at the column limit" do
    travel_to Date.new(2026, 6, 15) do
      patch "/recurrences/#{@rule.id}.json", params: {
        repeat: 1, interval: 1, type: 3, day_of_month: 1, amount: "9999999999.99"
      }, headers: @headers, as: :json
      assert_response :success
      assert_equal 9_999_999_999.99, @rule.reload.rule["amount"]
    end
  end

  test "index exposes the override and the effective amount" do
    @rule.update!(rule: @rule.rule.merge("amount" => 12.5))
    get recurrences_path, headers: @headers, as: :json
    assert_response :success
    row = JSON.parse(response.body).find { |r| r["id"] == @rule.id }
    assert_equal 12.5, row["amount_override"]
    assert_equal 12.5, row["effective_amount"]
    assert_equal 800.0, row["master"]["amount"].to_f
  end
end
