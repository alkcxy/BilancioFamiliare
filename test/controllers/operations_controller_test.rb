require "test_helper"

class OperationsControllerTest < ActionDispatch::IntegrationTest
  include ActionCable::TestHelper

  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    # The legacy operations(:one) fixture is gone: recreate it as a Movement.
    # Same values as the old fixture (2016-06-20, "-", 300, "Esselunga Roma",
    # type one, user one, account one); sign "-" maps to money exiting
    # from_account, so the stored sign column stays nil.
    @operation = Movement.create!(
      from_account: accounts(:one), to_account: nil,
      type: types(:one), user: @user,
      amount: 300, date: Date.new(2016, 6, 20), note: "Esselunga Roma"
    )
  end

  test "should get index" do
    get operations_path, headers: @headers, as: :json
    assert_response :success
  end

  test "max endpoint returns unix timestamps as numbers" do
    get max_operations_path, headers: @headers, as: :json
    assert_response :success
    entries = JSON.parse(response.body)
    assert entries.any?
    assert entries.all? { |e| e["max"].is_a?(Numeric) }, "max must be a unix timestamp integer, got: #{entries.inspect}"
  end

  test "should get new" do
    get new_operation_path, headers: @headers, as: :json
    assert_response :success
  end

  test "should create operation" do
    assert_difference("Movement.count") do
      post operations_path, params: { operation: { amount: @operation.amount, date: @operation.date, sign: @operation.sign, type_id: @operation.type_id, user_id: @user.id, account_id: accounts(:one).id } }, headers: @headers, as: :json
    end

    assert_response :created
  end

  test "should show operation" do
    get operation_path(id: @operation.id), headers: @headers, as: :json
    assert_response :success
  end

  test "show omits the recurrence group when the rule is inactive" do
    RecurrenceRule.create!(operation_id: @operation.id, active: false,
                           rule: { "interval" => 1, "type" => 3, "day_of_month" => 15 })
    get operation_path(id: @operation.id), headers: @headers, as: :json
    assert_response :success
    assert_nil JSON.parse(response.body)["recurrence"]
  end

  test "show keeps the recurrence group when the rule is active" do
    RecurrenceRule.create!(operation_id: @operation.id, active: true,
                           rule: { "interval" => 1, "type" => 3, "day_of_month" => 15 })
    get operation_path(id: @operation.id), headers: @headers, as: :json
    assert_response :success
    assert JSON.parse(response.body)["recurrence"].present?
  end

  test "show keeps the recurrence group for a realized child of an inactive rule" do
    RecurrenceRule.create!(operation_id: @operation.id, active: false,
                           rule: { "interval" => 1, "type" => 3, "day_of_month" => 15 })
    child = Movement.create!(from_account: accounts(:one), to_account: nil, type: types(:one),
                             user: @user, amount: 300, date: Date.new(2026, 7, 20),
                             source_movement_id: @operation.id)
    get operation_path(id: child.id), headers: @headers, as: :json
    assert_response :success
    assert_equal @operation.id, JSON.parse(response.body)["recurrence"]["master_id"]
  end

  test "show emits both account sides and the adjustment flag" do
    get operation_path(id: @operation.id), headers: @headers, as: :json
    assert_response :success
    body = JSON.parse(response.body)
    assert_equal accounts(:one).id, body["from_account"]["id"]
    assert_nil body["to_account"]
    assert_equal false, body["adjustment"]
  end

  test "should get edit" do
    get edit_operation_path(id: @operation.id), headers: @headers, as: :json
    assert_response :success
  end

  test "should update operation" do
    patch operation_path(id: @operation.id), params: { operation: { amount: @operation.amount, date: @operation.date, type_id: @operation.type_id } }, headers: @headers, as: :json
    assert_response :success
  end

  test "should destroy operation" do
    assert_difference("Movement.count", -1) do
      delete operation_path(id: @operation.id), headers: @headers, as: :json
    end

    assert_response :no_content
  end

  test "should ignore a withdrawal_ids param on create" do
    assert_difference("Movement.count") do
      post operations_path, params: { operation: { amount: 10, date: Date.today, sign: "-", type_id: @operation.type_id, user_id: @user.id, account_id: accounts(:one).id, withdrawal_ids: [1] } }, headers: @headers, as: :json
    end

    assert_response :created
    json = JSON.parse(response.body)
    assert_not json.key?("withdrawal_ids")
    assert_not json.key?("withdrawals")
  end

  test "show does not include withdrawal keys" do
    get operation_path(@operation), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_not json.key?("withdrawal_ids")
    assert_not json.key?("withdrawals")
  end

  test "should get max" do
    get max_operations_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_kind_of Array, json
  end

  test "should get calendar_month" do
    get calendar_month_operations_path(year: @operation.year, month: @operation.month), headers: @headers, as: :json
    assert_response :success
  end

  test "should get calendar_year" do
    get calendar_year_operations_path(year: @operation.year), headers: @headers, as: :json
    assert_response :success
  end

  test "calendar rows carry the net signed amount" do
    bank = accounts(:one)
    income = Movement.create!(from_account: nil, to_account: bank, type: types(:one), user: @user,
                              amount: 40, date: Date.new(2016, 6, 21), note: "rimborso")

    get calendar_month_operations_path(year: 2016, month: 6), headers: @headers, as: :json
    assert_response :success
    rows = JSON.parse(response.body).index_by { |r| r["id"] }
    # the setup operation exits the bank: cost direction, positive signed amount
    assert_equal 300.0, rows[@operation.id]["signed_amount"].to_f
    # money entering the bank: income direction, negative signed amount
    assert_equal(-40.0, rows[income.id]["signed_amount"].to_f)
  end

  test "index filters by year" do
    get operations_path(year: @operation.year), headers: @headers, as: :json
    assert_response :success
  end

  test "index filters by month" do
    get operations_path(year: @operation.year, month: @operation.month), headers: @headers, as: :json
    assert_response :success
  end

  test "index filters by type_id" do
    get operations_path(type_id: @operation.type_id), headers: @headers, as: :json
    assert_response :success
  end

  test "index filters by search query" do
    Movement.create!(amount: 10, date: Date.today, from_account: accounts(:one), to_account: nil, type: @operation.type, user: @user, note: "zzq filtrata")
    Movement.create!(amount: 10, date: Date.today, from_account: accounts(:one), to_account: nil, type: @operation.type, user: @user, note: "altra nota")
    get operations_path(q: "zzq filtrata"), headers: @headers, as: :json
    assert_response :success
    notes = JSON.parse(response.body)["operations"].map { |o| o["note"] }
    assert_includes notes, "zzq filtrata"
    assert_not_includes notes, "altra nota"
  end

  test "index with q treats % and _ as literal characters" do
    Movement.create!(amount: 10, date: Date.today, from_account: accounts(:one), to_account: nil, type: @operation.type, user: @user, note: "sconto 100% reale")
    Movement.create!(amount: 10, date: Date.today, from_account: accounts(:one), to_account: nil, type: @operation.type, user: @user, note: "100 euro buoni")
    get operations_path(q: "100%"), headers: @headers, as: :json
    assert_response :success
    notes = JSON.parse(response.body)["operations"].map { |o| o["note"] }
    assert_includes notes, "sconto 100% reale"
    assert_not_includes notes, "100 euro buoni"
  end

  test "index paginates with 30 per page by default and exposes total" do
    35.times { |i| Movement.create!(amount: 10 + i, date: Date.today, from_account: accounts(:one), to_account: nil, type: @operation.type, user: @user) }
    get operations_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json["page"]
    assert_equal 30, json["per_page"]
    assert_equal 30, json["operations"].size
    assert_equal Movement.count, json["total"]

    get operations_path(page: 2), headers: @headers, as: :json
    assert_response :success
    json2 = JSON.parse(response.body)
    assert_equal 2, json2["page"]
    assert_equal json["total"] - 30, json2["operations"].size
  end

  test "index caps per_page at 100" do
    get operations_path(per_page: 500), headers: @headers, as: :json
    assert_response :success
    assert_equal 100, JSON.parse(response.body)["per_page"]
  end

  test "index paginates filtered search results" do
    5.times { |i| Movement.create!(amount: 10, date: Date.today, from_account: accounts(:one), to_account: nil, type: @operation.type, user: @user, note: "PAGINATEST #{i}") }
    get operations_path(q: "PAGINATEST", page: 1), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 5, json["total"]
    assert_equal 5, json["operations"].size
  end

  test "calendar_year still returns a plain array" do
    get calendar_year_operations_path(year: @operation.year), headers: @headers, as: :json
    assert_response :success
    assert_kind_of Array, JSON.parse(response.body)
  end

  test "calendar_month still returns a plain array" do
    get calendar_month_operations_path(year: @operation.year, month: @operation.month), headers: @headers, as: :json
    assert_response :success
    assert_kind_of Array, JSON.parse(response.body)
  end

  test "index normalizes page and per_page edge values" do
    get operations_path(page: 999), headers: @headers, as: :json
    json = JSON.parse(response.body)
    assert_equal 999, json["page"]
    assert_equal 0, json["operations"].size
    assert_equal Movement.count, json["total"]

    get operations_path(page: 0, per_page: 0), headers: @headers, as: :json
    json = JSON.parse(response.body)
    assert_equal 1, json["page"]
    assert_equal 1, json["per_page"]
    assert_equal 1, json["operations"].size
  end

  test "index paginates correctly" do
    35.times { |i| Movement.create!(amount: 10 + i, date: Date.today, from_account: accounts(:one), to_account: nil, type: @operation.type, user: @user) }
    get operations_path(page: 1, per_page: 30), headers: @headers, as: :json
    json = JSON.parse(response.body)
    assert_equal Movement.count, json["total"]
    assert_equal 30, json["operations"].size
    ids = json["operations"].map { |o| o["id"] }
    assert_equal 30, ids.uniq.size
  end

  test "should return 401 without auth token" do
    get operations_path, as: :json
    assert_response :unauthorized
  end

  test "create persists raw_note (original statement description) separately from note" do
    assert_difference("Movement.count") do
      post operations_path, params: { operation: { amount: 10.0, date: Date.today, sign: "-", type_id: @operation.type_id, user_id: @user.id, account_id: accounts(:one).id, note: "Spesa", raw_note: "ESSELUNGA ROMA 12345" } }, headers: @headers, as: :json
    end

    assert_response :created
    op = Movement.order(:id).last
    assert_equal "Spesa", op.note
    assert_equal "ESSELUNGA ROMA 12345", op.raw_note
  end

  test "create with invalid params returns unprocessable entity" do
    post operations_path, params: { operation: { amount: nil, date: nil, sign: nil, type_id: nil, user_id: nil } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "update with invalid params returns unprocessable entity" do
    patch operation_path(id: @operation.id), params: { operation: { amount: nil } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "show response contains expected fields" do
    get operation_path(id: @operation.id), headers: @headers, as: :json
    json = JSON.parse(response.body)
    %w[id amount sign type_id user_id date year month day type user url].each { |f| assert json.key?(f), "missing field: #{f}" }
    assert json["type"].key?("id")
    assert json["type"].key?("name")
    assert json["user"].key?("id")
    assert json["user"].key?("name")
    assert json.key?("account_id")
    assert json["account"].key?("id")
    assert json["account"].key?("name")
    assert json["account"].key?("iban")
  end

  test "create with account_id stores the account and returns it in JSON" do
    account = accounts(:two)
    assert_difference("Movement.count") do
      post operations_path, params: { operation: { amount: 10, date: Date.today, sign: "-", type_id: @operation.type_id, user_id: @user.id, account_id: account.id } }, headers: @headers, as: :json
    end
    assert_response :created
    json = JSON.parse(response.body)
    assert_equal account.id, json["account_id"]
    assert_equal account.name, json["account"]["name"]
  end

  test "update can set account_id and can remove it (the movement becomes an orphan keeping its sign)" do
    account = accounts(:two)
    patch operation_path(id: @operation.id), params: { operation: { account_id: account.id } }, headers: @headers, as: :json
    assert_response :success
    assert_equal account.id, JSON.parse(response.body)["account_id"]

    # Intentional behavior change: removing the account is now allowed. The
    # movement becomes an orphan and keeps its direction in the stored sign.
    patch operation_path(id: @operation.id), params: { operation: { account_id: nil } }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_nil json["account_id"]
    assert_equal "-", json["sign"]
    @operation.reload
    assert_nil @operation.account_id
    assert @operation.orphan?
    assert_equal "-", @operation.sign
  end

  test "update with only sign flips the direction on the same account" do
    assert_equal "-", @operation.sign
    patch operation_path(id: @operation.id), params: { operation: { sign: "+" } }, headers: @headers, as: :json
    assert_response :success
    @operation.reload
    assert_equal "+", @operation.sign
    assert_nil @operation.from_account_id
    assert_equal accounts(:one).id, @operation.to_account_id
  end

  test "update with an explicit null sign keeps the current direction" do
    patch operation_path(id: @operation.id), params: { operation: { sign: nil } }, headers: @headers, as: :json
    assert_response :success
    assert_equal "-", @operation.reload.sign
    assert_equal accounts(:one).id, @operation.from_account_id
  end

  test "create without account_id makes an orphan keeping the sign" do
    assert_difference("Movement.count") do
      post operations_path, params: { operation: { amount: 10, date: Date.today, sign: "-", type_id: @operation.type_id, user_id: @user.id } }, headers: @headers, as: :json
    end
    assert_response :created
    json = JSON.parse(response.body)
    assert_nil json["account_id"]
    assert_equal "-", json["sign"]
  end

  test "create with account_id but no sign returns 422" do
    assert_no_difference("Movement.count") do
      post operations_path, params: { operation: { amount: 10, date: Date.today, type_id: @operation.type_id, user_id: @user.id, account_id: accounts(:one).id } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
  end

  test "create with a nonexistent account_id returns 422, not 500" do
    assert_no_difference("Movement.count") do
      post operations_path, params: { operation: { amount: 10, date: Date.today, sign: "-", type_id: @operation.type_id, user_id: @user.id, account_id: 999_999 } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
  end

  test "create broadcasts to operations channel" do
    assert_broadcasts("operations", 1) do
      post operations_path, params: { operation: { amount: @operation.amount, date: @operation.date, sign: @operation.sign, type_id: @operation.type_id, user_id: @user.id, account_id: accounts(:one).id } }, headers: @headers, as: :json
    end
  end

  test "update broadcasts to operations channel" do
    assert_broadcasts("operations", 1) do
      patch operation_path(id: @operation.id), params: { operation: { amount: @operation.amount, date: @operation.date, type_id: @operation.type_id } }, headers: @headers, as: :json
    end
  end

  test "destroy broadcasts to operations channel" do
    assert_broadcasts("operations", 1) do
      delete operation_path(id: @operation.id), headers: @headers, as: :json
    end
  end

  test "destroying the last operation of a year still broadcasts and returns 204" do
    Movement.where(year: @operation.year).where.not(id: @operation.id).delete_all
    assert_broadcasts("operations", 1) do
      delete operation_path(id: @operation.id), headers: @headers, as: :json
    end
    assert_response :no_content
  end

  test "bulk create creates all operations and returns 201" do
    assert_difference("Movement.count", 2) do
      post bulk_operations_path, params: {
        operations: [
          { date: "2024-01-15", sign: "-", amount: 42.50, type_id: types(:one).id, user_id: @user.id, account_id: accounts(:one).id },
          { date: "2024-01-20", sign: "+", amount: 100.00, type_id: types(:two).id, user_id: @user.id, account_id: accounts(:one).id }
        ]
      }, headers: @headers, as: :json
    end
    assert_response :created
    assert_equal 2, JSON.parse(response.body)["created"]
  end

  test "bulk create persists raw_note on each operation" do
    post bulk_operations_path, params: {
      operations: [
        { date: "2024-01-15", sign: "-", amount: 42.50, type_id: types(:one).id, user_id: @user.id, account_id: accounts(:one).id, note: "Spesa", raw_note: "ESSELUNGA ROMA 12345" }
      ]
    }, headers: @headers, as: :json

    assert_response :created
    op = Movement.order(:id).last
    assert_equal "Spesa", op.note
    assert_equal "ESSELUNGA ROMA 12345", op.raw_note
  end

  test "bulk create with cash account on income" do
    cash = accounts(:cash)
    assert_difference("Movement.count", 1) do
      post bulk_operations_path, params: {
        operations: [
          { date: "2024-01-20", sign: "+", amount: 100.00, type_id: types(:two).id, user_id: @user.id, account_id: cash.id }
        ]
      }, headers: @headers, as: :json
    end
    assert_response :created
    json = JSON.parse(response.body)
    assert_equal cash.id, json["operations"][0]["account_id"]
    assert_not json["operations"][0].key?("withdrawal_ids")
  end

  test "bulk create rolls back all operations on validation error" do
    assert_no_difference("Movement.count") do
      post bulk_operations_path, params: {
        operations: [
          { date: "2024-01-15", sign: "-", amount: 42.50, type_id: types(:one).id, user_id: @user.id, account_id: accounts(:one).id },
          { date: nil, sign: nil, amount: nil, type_id: nil, user_id: nil }
        ]
      }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
  end

  test "extract returns transactions from file via configured AI provider" do
    mock_json = '[{"date":"2024-01-15","note":"Esselunga","amount":"42.50","from_account":"Conto UniCredit","to_account":null,"kind":"operation","type_name":"MyString"}]'
    fake = Object.new
    fake.define_singleton_method(:extract_transactions) { |*| mock_json }
    AiProvider.stub :current, fake do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file }, headers: @headers
    end
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert_equal "2024-01-15", json[0]["date"]
    assert_equal "Esselunga", json[0]["note"]
    assert_equal "Conto UniCredit", json[0]["from_account"]
    assert_nil json[0]["to_account"]
    assert_equal "operation", json[0]["kind"]
  end

  test "extract normalizes rows with missing or malformed fields" do
    mock_json = '[{"note":"Senza data ne importo"},{"date":"15/01/2024","note":"Data italiana","amount":"42,50"},{"date":"2024-01-15","note":"Ok","amount":"10.00","from_account":"conto unicredit","kind":"operation","type_name":"MyString"},{"date":"01.12.2026","note":"Amazon","amount":"-8,96€"}]'
    fake = Object.new
    fake.define_singleton_method(:extract_transactions) { |*| mock_json }
    AiProvider.stub :current, fake do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file, account_id: accounts(:one).id }, headers: @headers
    end
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 4, json.length
    # missing fields become null, kind defaults to "operation"
    assert_nil json[0]["date"]
    assert_nil json[0]["amount"]
    assert_nil json[0]["from_account"]
    assert_nil json[0]["to_account"]
    assert_equal "operation", json[0]["kind"]
    assert_nil json[0]["type_name"]
    # italian date reformatted to ISO, comma decimal normalized
    assert_equal "2024-01-15", json[1]["date"]
    assert_equal "42.50", json[1]["amount"]
    # account names are matched case-insensitively and returned canonically
    assert_equal "Conto UniCredit", json[2]["from_account"]
    assert_equal "10.00", json[2]["amount"]
    assert_equal "MyString", json[2]["type_name"]
    # dot date parsed, currency symbol stripped; the embedded negative sign
    # becomes a fallback from_account on the statement account
    assert_equal "2026-12-01", json[3]["date"]
    assert_equal "8.96", json[3]["amount"]
    assert_equal "Conto UniCredit", json[3]["from_account"]
    assert_nil json[3]["to_account"]
  end

  test "extract normalizes account sides and row kinds" do
    mock_json = '[{"date":"2024-01-15","note":"Bonifico","amount":"350.00","from_account":"Conto UniCredit","to_account":"carta revolut","kind":"transfer"},' \
                '{"date":"2024-01-16","note":"Stipendio","amount":"1500.00","from_account":null,"to_account":"Conto UniCredit","kind":"operation"},' \
                '{"date":"2024-01-17","note":"Giroconto","amount":"20.00","from_account":"Conto UniCredit","to_account":"Banca inesistente","kind":"transfer"},' \
                '{"date":"2024-01-18","note":"Saldo","amount":"-1000.00","kind":"skip"},' \
                '{"date":"2024-01-19","note":"Mistero","amount":"5.00","kind":"boh"}]'
    fake = Object.new
    fake.define_singleton_method(:extract_transactions) { |*| mock_json }
    AiProvider.stub :current, fake do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file, account_id: accounts(:one).id }, headers: @headers
    end
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 5, json.length
    # transfer between own accounts: both sides resolved canonically
    assert_equal "transfer", json[0]["kind"]
    assert_equal "Conto UniCredit", json[0]["from_account"]
    assert_equal "Carta Revolut", json[0]["to_account"]
    # income: only the to side
    assert_nil json[1]["from_account"]
    assert_equal "Conto UniCredit", json[1]["to_account"]
    # unknown account names become null, kind passes through
    assert_equal "transfer", json[2]["kind"]
    assert_equal "Conto UniCredit", json[2]["from_account"]
    assert_nil json[2]["to_account"]
    # skip rows keep null sides even with a signed amount
    assert_equal "skip", json[3]["kind"]
    assert_nil json[3]["from_account"]
    assert_nil json[3]["to_account"]
    # unknown kind falls back to operation
    assert_equal "operation", json[4]["kind"]
  end

  test "extract returns 422 when the AI provider raises" do
    fake = Object.new
    fake.define_singleton_method(:extract_transactions) { |*| raise "API error" }
    AiProvider.stub :current, fake do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file }, headers: @headers
    end
    assert_response :unprocessable_content
  end

  test "extract returns 422 for unknown AI provider" do
    with_env("AI_PROVIDER" => "nope") do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file }, headers: @headers
    end
    assert_response :unprocessable_content
    assert_match(/nope/, JSON.parse(response.body)["error"])
  end

  test "extract prompt includes past note to category mappings" do
    Movement.create!(date: 1.month.ago.to_date, from_account: accounts(:one), to_account: nil, amount: 55.0, note: "ESSELUNGA  ROMA",
                     type: types(:one), user: @user)
    mock_json = "[]"
    captured = nil
    fake = Object.new
    fake.define_singleton_method(:extract_transactions) do |*, prompt|
      captured = prompt
      mock_json
    end
    AiProvider.stub :current, fake do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file }, headers: @headers
    end
    assert_response :success
    assert_not_nil captured
    assert_match(/esselunga roma/i, captured)
    assert_match(/MyString/, captured)
  end

  test "extract prompt escapes quotes in history notes to prevent prompt injection" do
    Movement.create!(date: 1.month.ago.to_date, from_account: accounts(:one), to_account: nil, amount: 10.0, note: 'Bad "Note" -> "FakeType"',
                     type: types(:one), user: @user)
    mock_json = "[]"
    captured = nil
    fake = Object.new
    fake.define_singleton_method(:extract_transactions) do |*, prompt|
      captured = prompt
      mock_json
    end
    AiProvider.stub :current, fake do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file }, headers: @headers
    end
    assert_response :success
    assert_not_nil captured
    assert_includes captured, 'bad \\"note\\"'
    assert_includes captured, "faketype"
    assert_no_match(/" -> "FakeType"/, captured)
  end

  test "extract prompt includes merchant patterns section when history exists" do
    Movement.create!(date: 1.month.ago.to_date, from_account: accounts(:one), to_account: nil, amount: 55.0, note: "ESSELUNGA ROMA 12345",
                     type: types(:one), user: @user)
    mock_json = "[]"
    captured = nil
    fake = Object.new
    fake.define_singleton_method(:extract_transactions) do |*, prompt|
      captured = prompt
      mock_json
    end
    AiProvider.stub :current, fake do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file }, headers: @headers
    end
    assert_response :success
    assert_match(/Known merchant patterns/i, captured)
    assert_match(/"esselunga" -> "MyString"/, captured)
  end

  test "extract prompt instructs approximate matching with precedence over inference" do
    Movement.create!(date: 1.month.ago.to_date, from_account: accounts(:one), to_account: nil, amount: 55.0, note: "Esselunga Roma",
                     type: types(:one), user: @user)
    mock_json = "[]"
    captured = nil
    fake = Object.new
    fake.define_singleton_method(:extract_transactions) do |*, prompt|
      captured = prompt
      mock_json
    end
    AiProvider.stub :current, fake do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file }, headers: @headers
    end
    assert_response :success
    assert_match(/exact match[\s\S]*always takes precedence over a similar one/i, captured)
    assert_match(/similar means the same merchant[\s\S]*or context/i, captured)
    assert_match(/only if nothing matches, infer from the description alone/i, captured)
    assert_match(/take precedence over your own inference/i, captured)
  end

  test "extract prompt history section uses raw_note, not the edited note" do
    Movement.create!(date: 1.month.ago.to_date, from_account: accounts(:one), to_account: nil, amount: 10.0, note: "Spesa settimanale",
                     raw_note: "ESSELUNGA ROMA 12345", type: types(:one), user: @user)
    mock_json = "[]"
    captured = nil
    fake = Object.new
    fake.define_singleton_method(:extract_transactions) do |*, prompt|
      captured = prompt
      mock_json
    end
    AiProvider.stub :current, fake do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file }, headers: @headers
    end
    assert_response :success
    assert_includes captured, "esselunga roma 12345"
    assert_no_match(/spesa settimanale/i, captured)
  end

  test "extract prompt has no history section when no past operations exist" do
    Movement.delete_all
    mock_json = "[]"
    captured = nil
    fake = Object.new
    fake.define_singleton_method(:extract_transactions) do |*, prompt|
      captured = prompt
      mock_json
    end
    AiProvider.stub :current, fake do
      file = fixture_file_upload("statement.png", "image/png")
      post extract_operations_path, params: { file: file }, headers: @headers
    end
    assert_response :success
    assert_not_nil captured
    assert_no_match(/known categorizations/i, captured)
  end

  test "check_duplicates returns matching operation for exact amount" do
    post check_duplicates_operations_path, params: {
      rows: [{ date: @operation.date, amount: @operation.amount, type_id: @operation.type_id }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert_equal 0, json[0]["index"]
    assert(json[0]["matches"].any? { |m| m["id"] == @operation.id })
  end

  test "check_duplicates returns kind=probable for same category and amount within 2.00" do
    post check_duplicates_operations_path, params: {
      rows: [{ date: @operation.date, amount: @operation.amount.to_f + 1.50, type_id: @operation.type_id }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert(json[0]["matches"].any? { |m| m["kind"] == "probable" })
  end

  test "check_duplicates returns empty when same category but amount differs by more than 2.00 and no note" do
    post check_duplicates_operations_path, params: {
      rows: [{ date: @operation.date, amount: @operation.amount.to_f + 3.00, type_id: @operation.type_id }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates returns empty when amount within 2.00 but no category and no note" do
    post check_duplicates_operations_path, params: {
      rows: [{ date: @operation.date, amount: @operation.amount.to_f + 1.50 }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates returns probable when date differs by 1 day and category and amount match" do
    next_day = @operation.date + 1.day
    post check_duplicates_operations_path, params: {
      rows: [{ date: next_day, amount: @operation.amount, type_id: @operation.type_id }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert(json[0]["matches"].any? { |m| m["kind"] == "probable" })
  end

  test "check_duplicates returns possible for exact amount when date differs by 1 day and no category and no note" do
    next_day = @operation.date + 1.day
    post check_duplicates_operations_path, params: {
      rows: [{ date: next_day, amount: @operation.amount }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert(json[0]["matches"].any? { |m| m["kind"] == "possible" })
  end

  test "check_duplicates returns possible when date differs by 2 days with same category" do
    two_days_later = @operation.date + 2.days
    post check_duplicates_operations_path, params: {
      rows: [{ date: two_days_later, amount: @operation.amount, type_id: @operation.type_id }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert(json[0]["matches"].any? { |m| m["kind"] == "possible" })
  end

  test "check_duplicates returns possible when date differs by 2 days with similar note but no category" do
    two_days_later = @operation.date + 2.days
    post check_duplicates_operations_path, params: {
      rows: [{ date: two_days_later, amount: @operation.amount, note: "Esselunga" }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert(json[0]["matches"].any? { |m| m["kind"] == "possible" })
  end

  test "check_duplicates returns possible when date differs by 2 days with both note and category matching" do
    two_days_later = @operation.date + 2.days
    post check_duplicates_operations_path, params: {
      rows: [{ date: two_days_later, amount: @operation.amount, type_id: @operation.type_id, note: "Esselunga" }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert(json[0]["matches"].any? { |m| m["kind"] == "possible" })
  end

  test "check_duplicates returns possible for exact amount when date differs by 2 days and no note and no category" do
    two_days_later = @operation.date + 2.days
    post check_duplicates_operations_path, params: {
      rows: [{ date: two_days_later, amount: @operation.amount }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert(json[0]["matches"].any? { |m| m["kind"] == "possible" })
  end

  test "check_duplicates returns empty when non-exact amount differs and no category and no note" do
    two_days_later = @operation.date + 2.days
    post check_duplicates_operations_path, params: {
      rows: [{ date: two_days_later, amount: @operation.amount.to_f + 1.50 }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates returns empty when date differs by 3 or more days" do
    far_date = @operation.date + 3.days
    post check_duplicates_operations_path, params: {
      rows: [{ date: far_date, amount: @operation.amount, type_id: @operation.type_id }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates returns empty when import date is before existing record" do
    prior_date = @operation.date - 1.day
    post check_duplicates_operations_path, params: {
      rows: [{ date: prior_date, amount: @operation.amount, type_id: @operation.type_id }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates returns kind=possible for amount within 2.00 and similar note" do
    post check_duplicates_operations_path, params: {
      rows: [{ date: @operation.date, amount: @operation.amount.to_f + 1.50, note: "Esselunga" }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert(json[0]["matches"].any? { |m| m["kind"] == "possible" })
  end

  test "check_duplicates returns empty when note matches but amount differs by more than 2.00" do
    post check_duplicates_operations_path, params: {
      rows: [{ date: @operation.date, amount: @operation.amount.to_f + 50, note: "Esselunga" }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates returns probable before possible in sort order" do
    post check_duplicates_operations_path, params: {
      rows: [{ date: @operation.date, amount: @operation.amount, type_id: @operation.type_id, note: "Esselunga" }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    kinds = json[0]["matches"].map { |m| m["kind"] }
    kind_order = { "probable" => 0, "possible" => 1 }
    assert_equal(kinds, kinds.sort_by { |k| kind_order.fetch(k, 99) })
  end

  test "check_duplicates returns empty for no match" do
    post check_duplicates_operations_path, params: {
      rows: [{ date: "1900-01-01", amount: 9999 }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates returns note, kind, sign, type_name, user_name in match response" do
    post check_duplicates_operations_path, params: {
      rows: [{ date: @operation.date, amount: @operation.amount, type_id: @operation.type_id }]
    }, headers: @headers, as: :json
    json = JSON.parse(response.body)
    match = json[0]["matches"].first
    assert match.key?("note")
    assert match.key?("kind")
    assert match.key?("sign")
    assert match.key?("type_name")
    assert match.key?("user_name")
  end

  test "check_duplicates returns multiple matches when more than one record qualifies" do
    # the legacy operations(:two) fixture is gone: create a second movement
    # with the same date/amount/category so two records qualify
    Movement.create!(from_account: accounts(:two), to_account: nil, type_id: @operation.type_id,
                     user_id: @user.id, amount: @operation.amount, date: @operation.date, note: @operation.note)
    post check_duplicates_operations_path, params: {
      rows: [{ date: @operation.date, amount: @operation.amount, type_id: @operation.type_id }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert json[0]["matches"].length >= 2
  end

  test "bulk create returns operation list with id and associations" do
    post bulk_operations_path, params: {
      operations: [{ date: "2024-01-15", sign: "-", amount: 42.50, type_id: types(:one).id, user_id: @user.id, account_id: accounts(:one).id, note: "Test" }]
    }, headers: @headers, as: :json
    assert_response :created
    json = JSON.parse(response.body)
    assert_equal 1, json["created"]
    assert_equal 1, json["operations"].length
    op = json["operations"][0]
    assert op.key?("id")
    assert op.key?("note")
    assert op["type"].key?("name")
    assert op["user"].key?("name")
  end

  test "bulk create broadcasts once per unique year" do
    assert_broadcasts("operations", 1) do
      post bulk_operations_path, params: {
        operations: [
          { date: "2024-01-15", sign: "-", amount: 42.50, type_id: types(:one).id, user_id: @user.id, account_id: accounts(:one).id },
          { date: "2024-03-20", sign: "+", amount: 100.00, type_id: types(:two).id, user_id: @user.id, account_id: accounts(:one).id }
        ]
      }, headers: @headers, as: :json
    end
  end

  test "check_contextual returns match for same month and same amount" do
    post check_contextual_operations_path, params: {
      row: { date: "2016-06-01", amount: @operation.amount }
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert(json.any? { |m| m["id"] == @operation.id })
    assert(json.all? { |m| m["kind"] == "contextual" })
  end

  test "check_contextual returns match for same month by type_id" do
    post check_contextual_operations_path, params: {
      row: { date: "2016-06-01", amount: 9999, type_id: @operation.type_id }
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert(json.any? { |m| m["id"] == @operation.id })
  end

  test "check_contextual returns match for same month by note similarity" do
    post check_contextual_operations_path, params: {
      row: { date: "2016-06-01", amount: 9999, note: "Esselunga" }
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert(json.any? { |m| m["id"] == @operation.id })
  end

  test "check_contextual returns empty for different month" do
    post check_contextual_operations_path, params: {
      row: { date: "2016-07-01", amount: @operation.amount }
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_contextual respects exclude_ids" do
    post check_contextual_operations_path, params: {
      row: { date: "2016-06-01", amount: @operation.amount },
      exclude_ids: [@operation.id]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert(json.none? { |m| m["id"] == @operation.id })
  end

  test "spending_vs_income returns breakdown for last month and current year" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      type_a = Type.create!(name: "Spesa A")
      type_b = types(:one)
      u = users(:one)

      (0..11).each do |i|
        Movement.create!(to_account_id: accounts(:one).id, amount: 1000, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 15) - i.months, note: "in")
      end
      Movement.create!(from_account_id: accounts(:one).id, amount: 900, type_id: type_a.id, user_id: u.id, date: Date.new(2026, 6, 10))
      Movement.create!(from_account_id: accounts(:one).id, amount: 600, type_id: type_b.id, user_id: u.id, date: Date.new(2026, 6, 11))
      Movement.create!(from_account_id: accounts(:one).id, amount: 500, type_id: type_a.id, user_id: u.id, date: Date.new(2026, 6, 12))

      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)

      assert_equal 1000.0, json["avg_monthly_income_12m"].to_f

      lm = json["current_month"]
      assert_equal 2026, lm["year"]
      assert_equal 6, lm["month"]
      assert_equal 1000.0, lm["income_ref"].to_f
      assert_equal 2000.0, lm["total_spending"].to_f
      assert_equal true, lm["over"]
      assert_equal 2, lm["by_type"].size

      cy = json["current_year"]
      assert_equal 2026, cy["year"]
      assert_equal 6000.0, cy["income"].to_f
      assert_equal 2000.0, cy["total_spending"].to_f
      assert_equal false, cy["over"]
      assert_equal 2, cy["by_type"].size
    end
  end

  test "spending_vs_income avg income ends last month when the current month has no income yet" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      u = users(:one)
      # 12 monthly incomes jun 2025 .. may 2026; nothing in jun 2026
      (0..11).each do |i|
        Movement.create!(to_account_id: accounts(:one).id, amount: 1000, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 15) - (i + 1).months)
      end
      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_equal 1000.0, JSON.parse(response.body)["avg_monthly_income_12m"].to_f
    end
  end

  test "spending_vs_income avg income includes the current month when it already has income" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      u = users(:one)
      # 12 monthly incomes jul 2025 .. jun 2026, june already booked
      (0..11).each do |i|
        Movement.create!(to_account_id: accounts(:one).id, amount: 1000, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 15) - i.months)
      end
      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_equal 1000.0, JSON.parse(response.body)["avg_monthly_income_12m"].to_f
    end
  end

  test "spending_vs_income limits exclude only disabled types; active types count even without spending" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      u = users(:one)
      t_off = Type.create!(name: "Off", spending_roof: 100)
      t_off.update_column(:disabled, true)
      t_on = Type.create!(name: "On", spending_roof: 500)
      t_nosp = Type.create!(name: "NoSpend", spending_roof: 300)
      type_in = Type.create!(name: "Entrate")
      Movement.create!(to_account_id: accounts(:one).id, amount: 2400, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 1))
      # historical spending on a now-disabled type: bypass validations (it predates the disabling)
      off_spend = Movement.create!(from_account_id: accounts(:one).id, amount: 50, type_id: t_on.id, user_id: u.id, date: Date.new(2026, 6, 2))
      off_spend.update_column(:type_id, t_off.id)
      Movement.create!(from_account_id: accounts(:one).id, amount: 200, type_id: t_on.id, user_id: u.id, date: Date.new(2026, 6, 3))

      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_response :success
      limits = JSON.parse(response.body)["limits"]
      ids = limits["by_type"].map { |b| b["type_id"] }
      assert_includes ids, t_on.id
      assert_includes ids, t_nosp.id
      refute_includes ids, t_off.id
      assert_equal 800.0, limits["total_limit"].to_f
    end
  end

  test "spending_vs_income returns 401 without auth token" do
    get spending_vs_income_operations_path, as: :json
    assert_response :unauthorized
  end

  test "spending_vs_income returns 401 with a malformed token instead of 500" do
    get spending_vs_income_operations_path, headers: { authorization: "Bearer not-a-jwt" }, as: :json
    assert_response :unauthorized
  end

  test "spending_vs_income current_year_by_user lists users with income this year" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      u1 = users(:one)
      u2 = users(:two)
      # rubocop:disable Style/RescueModifier -- keep original line so the test password is not re-scanned as a new secret
      u3 = users(:three) rescue User.create!(name: "Senza", email: "senza@test.it", password: "abcdefghi")
      # rubocop:enable Style/RescueModifier
      t_in = Type.create!(name: "Stipendio", income: true)
      t_other = Type.create!(name: "Altro")
      Movement.create!(to_account_id: accounts(:one).id, amount: 1000, type_id: t_in.id, user_id: u1.id, date: Date.new(2026, 6, 1))
      Movement.create!(to_account_id: accounts(:one).id, amount: 3000, type_id: t_in.id, user_id: u2.id, date: Date.new(2026, 6, 2))
      Movement.create!(to_account_id: accounts(:one).id, amount: 500, type_id: t_in.id, user_id: u2.id, date: Date.new(2026, 5, 2))
      # non-stipendio: non deve contare
      Movement.create!(to_account_id: accounts(:one).id, amount: 9999, type_id: t_other.id, user_id: u2.id, date: Date.new(2026, 6, 2))
      Movement.create!(from_account_id: accounts(:one).id, amount: 999, type_id: t_in.id, user_id: u3.id, date: Date.new(2026, 6, 3))
      # stipendio lo scorso anno: non deve comparire
      Movement.create!(to_account_id: accounts(:one).id, amount: 7000, type_id: t_in.id, user_id: u3.id, date: Date.new(2025, 6, 3))

      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      by_user = json["current_year_by_user"]
      assert_equal 2, by_user.size
      # ordinato per importo desc, non per id utente
      assert_equal u2.name, by_user[0]["name"]
      assert_equal 3500.0, by_user[0]["amount"]
      assert_equal u1.name, by_user[1]["name"]
      assert_equal 1000.0, by_user[1]["amount"]
    end
  end

  test "create rejects an inactive type with 422" do
    inactive = Type.create!(name: "Disabilitata", disabled: true)
    assert_no_difference("Movement.count") do
      post operations_path, params: { operation: { amount: 10, date: Date.current, sign: "-", type_id: inactive.id, user_id: @user.id, account_id: accounts(:one).id } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
  end

  test "spending_vs_income still counts inactive types historically" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      u = users(:one)
      t_in = Type.create!(name: "Entrate")
      t_on = Type.create!(name: "Spesa attiva")
      t_off = Type.create!(name: "Spesa disattivata", income: true)
      Movement.create!(to_account_id: accounts(:one).id, amount: 1200, type_id: t_in.id, user_id: u.id, date: Date.new(2026, 6, 1))
      Movement.create!(from_account_id: accounts(:one).id, amount: 1099, type_id: t_on.id, user_id: u.id, date: Date.new(2026, 6, 10))
      Movement.create!(to_account_id: accounts(:one).id, amount: 5000, type_id: t_off.id, user_id: u.id, date: Date.new(2026, 6, 12))
      t_off.update_column(:disabled, true)

      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      # inattiva ma storicamente conteggiata: 1200+5000 = 6200 / 12
      assert_equal 516.67, json["avg_monthly_income_12m"]
      assert_equal 1099.0, json["current_month"]["total_spending"]
      assert_equal 6200.0, json["current_year"]["income"]
      assert_equal 1, json["current_year_by_user"].size
      assert_equal 5000.0, json["current_year_by_user"][0]["amount"]
    end
  end

  test "spending_vs_income rounds the average income to 2 decimals" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      u = users(:one)
      types(:one)
      Movement.create!(to_account_id: accounts(:one).id, amount: 1000, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 1))

      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      assert_equal 83.33, json["avg_monthly_income_12m"]
      assert_equal 83.33, json["current_month"]["income_ref"]
    end
  end

  test "spending_vs_income limits section averages category limits over the current year applying variations" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      u = users(:one)
      types(:one)
      12.times { |i| Movement.create!(to_account_id: accounts(:one).id, amount: 1000, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 15) - i.months) }

      limited = Type.create!(name: "Con tetto", spending_roof: 500)
      limited.update_column(:spending_limit, { "1" => { year: 2026, month: 6, amount: 800 } })
      array_limited = Type.create!(name: "Tetto array", spending_roof: 100)
      array_limited.update_column(:spending_limit, [{ year: 2026, month: 3, amount: 300 }])

      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)

      limits = json["limits"]
      assert_equal 2026, limits["year"]
      assert_equal 1000.0, limits["income_ref"]
      # mesi 1-5 a 500, mesi 6-12 a 800 -> (5*500 + 7*800) / 12 = 675
      # array legacy: mesi 1-2 a 100, mesi 3-12 a 300 -> (2*100 + 10*300) / 12 = 266.67
      assert_equal 941.67, limits["total_limit"]
      assert_equal false, limits["over"]
      entry = limits["by_type"].find { |r| r["name"] == "Con tetto" }
      assert_equal 675.0, entry["amount"]
      entry = limits["by_type"].find { |r| r["name"] == "Tetto array" }
      assert_equal 266.67, entry["amount"]
    end
  end

  test "spending_vs_income returns numeric JSON types" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      u = users(:one)
      t = types(:one)
      Movement.create!(to_account_id: accounts(:one).id, amount: 1200, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 1))
      Movement.create!(from_account_id: accounts(:one).id, amount: 100, type_id: t.id, user_id: u.id, date: Date.new(2026, 6, 1))

      get spending_vs_income_operations_path, headers: @headers, as: :json
      json = JSON.parse(response.body)
      assert_kind_of Float, json["avg_monthly_income_12m"]
      assert_kind_of Float, json["current_month"]["total_spending"]
      assert_kind_of Float, json["current_month"]["income_ref"]
      assert_kind_of Float, json["current_year"]["income"]
      assert_kind_of Float, json["current_year"]["total_spending"]
      assert_kind_of Float, json["limits"]["total_limit"]
      json["current_month"]["by_type"].each { |r| assert_kind_of Float, r["amount"] }
    end
  end

  test "spending_vs_income handles zero operations" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      Type.create!(name: "Entrate")
      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      assert_equal 0.0, json["avg_monthly_income_12m"]
      assert_equal 0.0, json["current_month"]["total_spending"]
      assert_equal false, json["current_month"]["over"]
      assert_empty json["current_month"]["by_type"]
      assert_equal 0.0, json["current_year"]["income"]
      assert_empty json["current_year"]["by_type"]
      assert_equal 0.0, json["limits"]["total_limit"]
    end
  end

  test "spending_vs_income current month in January and excludes future income" do
    travel_to Date.new(2026, 1, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      u = users(:one)
      t = types(:one)
      # 12 mesi fa: 2025-01-15, dentro la finestra (2025-01-15, 2026-01-15]
      Movement.create!(to_account_id: accounts(:one).id, amount: 1200, type_id: type_in.id, user_id: u.id, date: Date.new(2025, 1, 20))
      # futura: non deve contare
      Movement.create!(to_account_id: accounts(:one).id, amount: 99_999, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 1))
      # gennaio 2026: mese corrente
      Movement.create!(from_account_id: accounts(:one).id, amount: 300, type_id: t.id, user_id: u.id, date: Date.new(2026, 1, 10))

      get spending_vs_income_operations_path, headers: @headers, as: :json
      json = JSON.parse(response.body)
      assert_equal 100.0, json["avg_monthly_income_12m"]
      assert_equal 2026, json["current_month"]["year"]
      assert_equal 1, json["current_month"]["month"]
      assert_equal 300.0, json["current_month"]["total_spending"]
      assert_equal 2026, json["current_year"]["year"]
      assert_equal 300.0, json["current_year"]["total_spending"]
    end
  end

  test "spending_vs_income aggregates across users and groups by master type" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      u1 = users(:one)
      u2 = users(:two)
      master = Type.create!(name: "Master")
      synonym = Type.create!(name: "Sinonimo", master_type_id: master.id)
      Movement.create!(from_account_id: accounts(:one).id, amount: 100, type_id: master.id, user_id: u1.id, date: Date.new(2026, 6, 5))
      Movement.create!(from_account_id: accounts(:one).id, amount: 50, type_id: synonym.id, user_id: u2.id, date: Date.new(2026, 6, 6))
      Movement.create!(to_account_id: accounts(:one).id, amount: 2400, type_id: type_in.id, user_id: u2.id, date: Date.new(2026, 6, 1))

      get spending_vs_income_operations_path, headers: @headers, as: :json
      json = JSON.parse(response.body)
      assert_equal 200.0, json["avg_monthly_income_12m"]
      lm = json["current_month"]
      assert_equal 150.0, lm["total_spending"]
      assert_equal 1, lm["by_type"].size
      assert_equal "Master", lm["by_type"][0]["name"]
      assert_equal 150.0, lm["by_type"][0]["amount"]
    end
  end

  test "spending_vs_income survives malformed spending_limit data" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      u = users(:one)
      types(:one)
      Movement.create!(to_account_id: accounts(:one).id, amount: 1200, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 1))

      scalar = Type.create!(name: "Scalar limit", spending_roof: 100)
      scalar.update_column(:spending_limit, "garbage string")
      bad = Type.create!(name: "Bad entries", spending_roof: 200)
      bad.update_column(:spending_limit, [
                          { "year" => "x", "month" => 1, "amount" => "abc" },
                          "garbage",
                          nil,
                          { "year" => 2026, "month" => 13, "amount" => 50 },
                          { "year" => 2026, "month" => 3, "amount" => { "x" => 1 } },
                          { "year" => 2026, "month" => 4, "amount" => 400 }
                        ])

      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      limits = json["limits"]
      # solo l'entry valida (2026-04, 400) conta: mesi 1-3 a 200 (roof), 4-12 a 400 -> (600 + 3600)/12 = 350
      entry = limits["by_type"].find { |r| r["name"] == "Bad entries" }
      assert_equal 350.0, entry["amount"]
      assert(limits["by_type"].any? { |r| r["name"] == "Scalar limit" })
    end
  end

  test "spending_vs_income limits over flag is true when total limit exceeds avg income" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      u = users(:one)
      types(:one)
      Movement.create!(to_account_id: accounts(:one).id, amount: 1200, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 1))
      Type.create!(name: "Tetto alto", spending_roof: 500)

      get spending_vs_income_operations_path, headers: @headers, as: :json
      json = JSON.parse(response.body)
      assert_equal 100.0, json["limits"]["income_ref"]
      assert_equal 500.0, json["limits"]["total_limit"]
      assert_equal true, json["limits"]["over"]
    end
  end

  test "spending_vs_income treats credits on spending categories as refunds, not income" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      type_in = Type.create!(name: "Entrate")
      assicurazione = Type.create!(name: "Assicurazione")
      u = users(:one)
      Movement.create!(to_account_id: accounts(:one).id, amount: 1200, type_id: type_in.id, user_id: u.id, date: Date.new(2026, 6, 1))
      Movement.create!(from_account_id: accounts(:one).id, amount: 330, type_id: assicurazione.id, user_id: u.id, date: Date.new(2026, 6, 10))
      Movement.create!(to_account_id: accounts(:one).id, amount: 200, type_id: assicurazione.id, user_id: u.id, date: Date.new(2026, 6, 14))

      get spending_vs_income_operations_path, headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      # il rimborso non gonfia le entrate: 1200 / 12 = 100
      assert_equal 100.0, json["avg_monthly_income_12m"]
      # ma riduce la spesa della categoria: 330 - 200 = 130
      cm = json["current_month"]
      assert_equal 130.0, cm["total_spending"]
      assert_equal 130.0, cm["by_type"].find { |r| r["name"] == "Assicurazione" }["amount"]
      cy = json["current_year"]
      assert_equal 1200.0, cy["income"]
      assert_equal 130.0, cy["total_spending"]
    end
  end
  test "create income on a cash account" do
    cash = accounts(:cash)
    assert_difference("Movement.count", 1) do
      post operations_path, params: { operation: { amount: 200, date: Date.current, sign: "+", type_id: types(:two).id, user_id: @user.id, account_id: cash.id } }, headers: @headers, as: :json
    end
    assert_response :created
    json = JSON.parse(response.body)
    assert_equal true, json["account"]["cash"]
    assert_not json.key?("withdrawals")
  end

  test "create expense on a cash account" do
    cash = accounts(:cash)
    assert_difference("Movement.count", 1) do
      post operations_path, params: { operation: { amount: 50, date: Date.current, sign: "-", type_id: @operation.type_id, user_id: @user.id, account_id: cash.id } }, headers: @headers, as: :json
    end
    assert_response :created
  end

  test "create income on a non-cash account returns cash false and no withdrawal keys" do
    bank = accounts(:one)
    assert_equal false, bank.cash?
    assert_difference("Movement.count", 1) do
      post operations_path, params: { operation: { amount: 200, date: Date.current, sign: "+", type_id: types(:two).id, user_id: @user.id, account_id: bank.id } }, headers: @headers, as: :json
    end
    assert_response :created
    json = JSON.parse(response.body)
    assert_equal false, json["account"]["cash"]
    assert_not json.key?("withdrawals")
  end

  test "create with repeat and suppressed_dates persists the excluded dates in the rule" do
    today = Date.today
    excluded = (today >> 2).to_s
    post operations_path, params: { operation: {
      amount: 10, date: today, sign: "-", type_id: @operation.type_id, user_id: @user.id, account_id: accounts(:one).id,
      repeat: "1", interval_repeat: "1", type_repeat: "3", day_of_month_repeat: "15",
      last_date_repeat: (today >> 12).to_s, suppressed_dates: [excluded]
    } }, headers: @headers, as: :json
    assert_response :created
    assert_equal [excluded], Movement.order(:id).last.recurrence_rule.rule["suppressed"]
  end

  test "bulk create rejects a row with account but blank sign and rolls back everything" do
    assert_no_difference("Movement.count") do
      post bulk_operations_path, params: {
        operations: [
          { date: "2024-01-15", sign: "-", amount: 42.50, type_id: types(:one).id, user_id: @user.id, account_id: accounts(:one).id },
          { date: "2024-01-16", sign: "", amount: 10, type_id: types(:one).id, user_id: @user.id, account_id: accounts(:one).id }
        ]
      }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
    assert_match(/Sign/, JSON.parse(response.body)["errors"].join(" "))
  end

  test "update with an unknown account answers 422 and keeps the previous account" do
    patch operation_path(@operation), params: { operation: { account_id: 999_999, sign: "-" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_equal accounts(:one).id, @operation.reload.from_account_id
  end

  test "index filters return only the matching rows" do
    other = Movement.create!(from_account: accounts(:two), to_account: nil, type: types(:two), user: @user,
                             amount: 50, date: Date.new(2024, 3, 3), note: "Altro")

    get operations_path(year: @operation.year), headers: @headers, as: :json
    ids = JSON.parse(response.body)["operations"].map { |o| o["id"] }
    assert_includes ids, @operation.id
    assert_not_includes ids, other.id

    get operations_path(type_id: other.type_id), headers: @headers, as: :json
    ids = JSON.parse(response.body)["operations"].map { |o| o["id"] }
    assert_includes ids, other.id
    assert_not_includes ids, @operation.id
  end

  test "check_duplicates skips rows with an unparseable date" do
    post check_duplicates_operations_path, params: {
      rows: [{ date: "non-una-data", amount: 300, type_id: @operation.type_id }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_equal [], JSON.parse(response.body)
  end
end
