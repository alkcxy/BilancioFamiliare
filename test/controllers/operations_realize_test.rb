require "test_helper"

class OperationsRealizeTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    Movement.delete_all
    RecurrenceRule.delete_all
    @type = Type.create!(name: "Affitto")
    @master = Movement.create!(from_account: accounts(:one), to_account: nil, type: @type, user: @user, amount: 800, date: Date.new(2026, 1, 1))
    # create the rule directly so no occurrence auto-materializes in setup
    @master.create_recurrence_rule!(rule: {
                                      "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 1, "last_date" => nil
                                    }, active: true)
  end

  test "GET calendar auto-materializes due occurrences of active rules as real operations" do
    travel_to Date.new(2026, 6, 15) do
      get calendar_month_operations_path(year: 2026, month: 5), headers: @headers, as: :json
      assert_response :success
      rows = JSON.parse(response.body)
      realized = rows.select { |o| o["source_operation_id"] == @master.id }
      assert_equal %w[2026-05-01], realized.map { |o| o["date"] }.sort
      assert_empty(rows.select { |o| o["planned"] == true })
      # june got its due occurrence too, idempotently
      get calendar_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      june_rows = JSON.parse(response.body)
      assert_equal(%w[2026-06-01], june_rows.select { |o| o["source_operation_id"] == @master.id }.map { |o| o["date"] })
      get calendar_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      assert_equal(1, JSON.parse(response.body).count { |o| o["source_operation_id"] == @master.id })
    end
  end

  test "POST /operations/:id/realize creates a real operation from the rule and hides that planned occurrence" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/realize.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :created
      assert_equal "application/json", response.media_type
      json = JSON.parse(response.body)
      assert_equal "2026-08-01", json["date"]
      assert_equal @master.id, json["source_operation_id"]
      assert_equal 800.0, json["amount"].to_f
      assert_nil json["planned"]

      # the master's JSON lists the realized occurrence for the preview
      get operation_path(@master), headers: @headers, as: :json
      realized = JSON.parse(response.body)["realized"]
      assert(realized.any? { |r| r["id"] == json["id"] && r["date"] == "2026-08-01" })

      # the realized child's show carries the recurrence group: master link, siblings, planned
      get operation_path(json["id"]), headers: @headers, as: :json
      rec = JSON.parse(response.body)["recurrence"]
      assert_equal @master.id, rec["master_id"]
      assert_equal "2026-01-01", rec["master_date"]
      assert_empty rec["siblings"]
      planned_dates = rec["planned"].map { |p| p["date"] }
      assert_includes planned_dates, "2026-09-01"
      assert_not_includes planned_dates, "2026-08-01"

      # the master's show lists the realized child as sibling
      get operation_path(@master), headers: @headers, as: :json
      rec = JSON.parse(response.body)["recurrence"]
      assert(rec["siblings"].any? { |s| s["id"] == json["id"] })

      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      rows = JSON.parse(response.body)
      planned = rows.select { |o| o["planned"] == true }
      assert_empty planned
      real = rows.find { |o| o["id"] == json["id"] }
      assert real, "the realized operation must appear as a real row"

      # deleting the real operation brings the planned occurrence back
      delete "/operations/#{json['id']}.json", headers: @headers, as: :json
      assert_response :success
      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      planned = JSON.parse(response.body).select { |o| o["planned"] == true }
      assert_equal 1, planned.size
      assert_equal "2026-08-01", planned.first["date"]
    end
  end

  test "realize rejects a date that is not an occurrence, a master without active rule, bad params" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/realize.json", params: { date: "2026-08-02" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "application/json", response.media_type
      assert_equal "date is not a planned occurrence of this operation", JSON.parse(response.body)["error"]

      post "/operations/#{@master.id}/realize.json", params: { date: "not-a-date" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "application/json", response.media_type
      assert_equal "invalid date", JSON.parse(response.body)["error"]

      @master.recurrence_rule.update!(active: false)
      post "/operations/#{@master.id}/realize.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "date is not a planned occurrence of this operation", JSON.parse(response.body)["error"]

      post "/operations/999999/realize.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :not_found
      assert_equal "application/json", response.media_type
      assert_equal "not found", JSON.parse(response.body)["error"]
    end
  end

  test "suppress/unsuppress return 422 with json body when the rule is inactive or missing, and are idempotent" do
    travel_to Date.new(2026, 6, 15) do
      @master.recurrence_rule.update!(active: false)
      post "/operations/#{@master.id}/suppress.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "application/json", response.media_type
      assert_equal "no active recurrence rule", JSON.parse(response.body)["error"]
      post "/operations/#{@master.id}/unsuppress.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "no active recurrence rule", JSON.parse(response.body)["error"]
      @master.recurrence_rule.update!(active: true)

      orphan = Movement.create!(from_account: accounts(:one), to_account: nil, type: @type, user: @user, amount: 10, date: Date.new(2026, 2, 1))
      post "/operations/#{orphan.id}/suppress.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "no active recurrence rule", JSON.parse(response.body)["error"]

      # double suppress does not duplicate the date (response and DB)
      post "/operations/#{@master.id}/suppress.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :success
      post "/operations/#{@master.id}/suppress.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :success
      assert_equal 1, JSON.parse(response.body)["suppressed"].count("2026-08-01")
      assert_equal 1, @master.recurrence_rule.reload.rule["suppressed"].count("2026-08-01")

      # unsuppress of a date that was never suppressed leaves the list unchanged
      post "/operations/#{@master.id}/unsuppress.json", params: { date: "2026-09-01" }, headers: @headers, as: :json
      assert_response :success
      assert_equal ["2026-08-01"], JSON.parse(response.body)["suppressed"]
    end
  end

  test "realize returns 422 with the from_account_id error when the balance is insufficient" do
    empty = Account.create!(name: "Conto vuoto", opening_balance: 0, opening_date: Date.new(2026, 6, 1), allow_negative: true)
    master = Movement.create!(from_account: empty, to_account: nil, type: @type, user: @user, amount: 800, date: Date.new(2026, 6, 1))
    master.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 1, "last_date" => nil }, active: true)
    empty.update!(allow_negative: false)

    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{master.id}/realize.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal "application/json", response.media_type
      assert_equal ["saldo del conto di uscita insufficiente"], JSON.parse(response.body)["from_account_id"]
      assert_empty Movement.where(source_movement_id: master.id)
    end
  end

  test "POST /operations/:id/suppress hides one planned occurrence and it stays hidden" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/suppress.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :success
      assert_includes JSON.parse(response.body)["suppressed"], "2026-08-01"

      # the show JSON carries suppressed so the form preview can exclude them
      get operation_path(@master), headers: @headers, as: :json
      assert_includes JSON.parse(response.body)["suppressed"], "2026-08-01"
      # and the recurrence group of the show lists removed dates
      assert_includes JSON.parse(response.body)["recurrence"]["suppressed"], "2026-08-01"

      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      rows = JSON.parse(response.body)
      assert_empty(rows.select { |o| o["planned"] == true })
      assert_empty(rows.select { |o| o["date"] == "2026-08-01" })
    end

    # still suppressed on a later read
    travel_to Date.new(2026, 9, 10) do
      get calendar_month_operations_path(year: 2026, month: 9), headers: @headers, as: :json
      assert_empty(JSON.parse(response.body).select { |o| o["planned"] == true })
    end
  end

  test "POST /operations/:id/unsuppress restores a suppressed planned occurrence" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/suppress.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :success
      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      assert_empty(JSON.parse(response.body).select { |o| o["planned"] == true })

      post "/operations/#{@master.id}/unsuppress.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :success
      assert_not_includes JSON.parse(response.body)["suppressed"], "2026-08-01"

      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      planned = JSON.parse(response.body).select { |o| o["planned"] == true }
      assert_equal 1, planned.size
      assert_equal "2026-08-01", planned.first["date"]

      # any valid date is fine / bad date / auth
      post "/operations/#{@master.id}/unsuppress.json", params: { date: "2026-08-02" }, headers: @headers, as: :json
      assert_response :success
      post "/operations/#{@master.id}/unsuppress.json", params: { date: "nope" }, headers: @headers, as: :json
      assert_response :unprocessable_content
      post "/operations/#{@master.id}/unsuppress.json", params: { date: "2026-08-01" }, as: :json
      assert_response :unauthorized
    end
  end

  test "suppress accepts any valid date (preview works on the not-yet-saved rule), rejects bad params, requires auth/scope" do
    # a date of the new, not-yet-saved rule is accepted even if not an occurrence of the stored one
    post "/operations/#{@master.id}/suppress.json", params: { date: "2026-08-02" }, headers: @headers, as: :json
    assert_response :success
    post "/operations/#{@master.id}/suppress.json", params: { date: "nope" }, headers: @headers, as: :json
    assert_response :unprocessable_content
    post "/operations/999999/suppress.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
    assert_response :not_found

    post "/operations/#{@master.id}/suppress.json", params: { date: "2026-08-01" }, as: :json
    assert_response :unauthorized

    _r, upd_token = ApiToken.create_with_token!(@user, name: "u", scopes: ["operations:update"])
    _r, read_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["operations:read"])
    post "/operations/#{@master.id}/suppress.json", params: { date: "2026-08-01" }, headers: { authorization: "Bearer #{read_token}" }, as: :json
    assert_response :forbidden
    post "/operations/#{@master.id}/suppress.json", params: { date: "2026-08-01" }, headers: { authorization: "Bearer #{upd_token}" }, as: :json
    assert_response :success
  end

  test "create with source_operation_id links the new operation to the rule (edit-and-confirm flow)" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations.json", params: { operation: {
        date: "2026-08-01", sign: "-", amount: 850, type_id: @type.id, user_id: @user.id,
        account_id: accounts(:one).id, source_operation_id: @master.id, note: "affitto agosto"
      } }, headers: @headers, as: :json
      assert_response :created
      json = JSON.parse(response.body)
      assert_equal @master.id, json["source_operation_id"]
      assert_equal 850.0, json["amount"].to_f

      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      rows = JSON.parse(response.body)
      assert_empty(rows.select { |o| o["planned"] == true })
      assert(rows.any? { |o| o["id"] == json["id"] })

      post "/operations.json", params: { operation: {
        date: "2026-08-02", sign: "-", amount: 100, type_id: @type.id, user_id: @user.id,
        account_id: accounts(:one).id, source_operation_id: @master.id
      } }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert JSON.parse(response.body)["source_operation_id"]
    end
  end

  test "realize requires auth and the operations:create scope for API tokens" do
    post "/operations/#{@master.id}/realize.json", params: { date: "2026-08-01" }, as: :json
    assert_response :unauthorized

    _r, create_token = ApiToken.create_with_token!(@user, name: "c", scopes: ["operations:create"])
    _r, read_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["operations:read"])

    post "/operations/#{@master.id}/realize.json", params: { date: "2026-08-01" }, headers: { authorization: "Bearer #{read_token}" }, as: :json
    assert_response :forbidden

    post "/operations/#{@master.id}/realize.json", params: { date: "2026-08-01" }, headers: { authorization: "Bearer #{create_token}" }, as: :json
    assert_response :created
  end

  test "POST realize applies the rule amount override and leaves the master untouched" do
    @master.recurrence_rule.update!(rule: @master.recurrence_rule.rule.merge("amount" => 12.5))
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/realize.json", params: { date: "2026-08-01" }, headers: @headers, as: :json
      assert_response :created
      json = JSON.parse(response.body)
      assert_equal 12.5, json["amount"].to_f
      assert_equal 12.5, Movement.find(json["id"]).amount.to_f
      assert_equal 800, @master.reload.amount, "the master keeps its own amount"
    end
  end

  test "realize and materialize of an orphan master keep the stored sign on the children" do
    orphan = Movement.create!(from_account: nil, to_account: nil, sign: "-", type: @type, user: @user,
                              amount: 50, date: Date.new(2026, 1, 1), note: "orfano")
    orphan.create_recurrence_rule!(rule: { "interval" => 1, "type" => 3, "day_of_month" => 1, "last_date" => nil }, active: true)

    travel_to Date.new(2026, 3, 15) do
      post "/operations/#{orphan.id}/realize.json", params: { date: "2026-04-01" }, headers: @headers, as: :json
      assert_response :created
      child = Movement.where(source_movement_id: orphan.id).last
      assert child.orphan?
      assert_equal "-", child.sign
      assert_equal "-", JSON.parse(response.body)["sign"]

      # materialize_due creates the due occurrences with the same stored sign
      Movement.materialize_due!
      children = Movement.where(source_movement_id: orphan.id)
      assert children.any?
      assert(children.all? { |c| c.orphan? && c.sign == "-" })
    end
  end
end

class OperationsPlannedRuleIdTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    Movement.delete_all
    RecurrenceRule.delete_all
    @type = Type.create!(name: "Affitto")
    @master = Movement.create!(from_account: accounts(:one), to_account: nil, type: @type, user: @user, amount: 800, date: Date.new(2026, 1, 1))
    @rule = @master.create_recurrence_rule!(rule: {
                                              "interval" => 1, "type" => 3, "week" => nil, "wday" => nil, "day_of_month" => 1, "last_date" => nil
                                            }, active: true)
  end

  test "calendar planned rows carry the rule id for the recurrence edit link" do
    travel_to Date.new(2026, 6, 15) do
      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      assert_response :success
      planned = JSON.parse(response.body).select { |o| o["planned"] == true }
      assert_equal 1, planned.size
      assert_equal @master.id, planned.first["master_id"]
      assert_equal @rule.id, planned.first["rule_id"]
    end
  end
end
