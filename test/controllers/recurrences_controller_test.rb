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
      recurrence = active["recurrence"]
      assert_equal @master.id, recurrence["master_id"]
      assert_equal "2026-01-01", recurrence["master_date"]
      assert_equal ["2026-03-01"], recurrence["suppressed"]
      # the due occurrences materialized by this very request are listed as created
      assert_equal %w[2026-02-01 2026-04-01 2026-05-01 2026-06-01],
                   recurrence["siblings"].map { |s| s["date"] }.sort
      planned = recurrence["planned"].map { |p| p["date"] }
      assert_includes planned, "2026-07-01"
      assert_not_includes planned, "2026-06-01", "past occurrences are not planned"
      assert_not_includes planned, "2026-03-01", "suppressed dates are not planned"
      july = recurrence["planned"].find { |p| p["date"] == "2026-07-01" }
      assert_equal 800.0, july["amount"].to_f
      assert_equal "-", july["sign"]

      inactive = rows.find { |r| r["master"]["id"] == inactive_master.id }
      assert_equal false, inactive["active"]
      assert_equal "transfer", inactive["kind"]
      assert_equal "ogni settimana il venerdì", inactive["summary"]
      assert_equal "2026-12-31", inactive["end_date"]
      assert_nil inactive["next_occurrence"]
      assert_empty inactive["recurrence"]["planned"]
    end
  end

  test "index lists suppressed future dates as removed dates in the recurrence group" do
    travel_to Date.new(2026, 6, 15) do
      @rule.update!(rule: @rule.rule.merge("suppressed" => ["2026-07-01"]))
      get recurrences_path, headers: @headers, as: :json
      row = JSON.parse(response.body).find { |r| r["id"] == @rule.id }
      recurrence = row["recurrence"]
      assert_includes recurrence["suppressed"], "2026-07-01"
      assert_not_includes recurrence["planned"].map { |p| p["date"] }, "2026-07-01"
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
      assert_equal(%w[2026-07-01], row["recurrence"]["planned"].map { |p| p["date"] })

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

  test "index excludes occurrences already realized and lists them as created" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/realize.json", params: { date: "2026-07-01" }, headers: @headers, as: :json
      assert_response :created
      realized_id = JSON.parse(response.body)["id"]

      get recurrences_path, headers: @headers, as: :json
      assert_response :success
      row = JSON.parse(response.body).find { |r| r["id"] == @rule.id }
      assert_equal "2026-08-01", row["next_occurrence"]
      recurrence = row["recurrence"]
      assert_not_includes recurrence["planned"].map { |p| p["date"] }, "2026-07-01"
      sibling = recurrence["siblings"].find { |s| s["date"] == "2026-07-01" }
      assert sibling, "the realized occurrence is listed among the created ones"
      assert_equal realized_id, sibling["id"], "siblings carry the real movement id for the detail link"
      assert_equal 800.0, sibling["amount"].to_f
      assert_equal "-", sibling["sign"]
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
      assert_empty row["recurrence"]["planned"]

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
end
