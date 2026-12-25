require "test_helper"

class AccountsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @account = accounts(:one)
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  test "index balance is not stale after a new operation (cache key includes operations/transfers stamp)" do
    account = Account.create!(name: "Conto fresco", opening_balance: 1000, opening_date: Date.new(2026, 1, 1))
    type = Type.create!(name: "Spesa test")
    old_caching = ActionController::Base.perform_caching
    old_cache = Rails.cache
    ActionController::Base.perform_caching = true
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    begin
      get accounts_path, headers: @headers, as: :json
      assert_response :success
      before = JSON.parse(response.body)["accounts"].find { |a| a["id"] == account.id }["balance"]
      assert_equal 1000.0, before

      op = Movement.create!(from_account_id: account.id, amount: 50, type_id: type.id, user_id: @user.id, date: Date.new(2026, 6, 10))
      # fixtures carry ~now timestamps: bump the stamp so the cache key changes
      op.update_column(:updated_at, Time.current + 60)

      get accounts_path, headers: @headers, as: :json
      assert_response :success
      after = JSON.parse(response.body)["accounts"].find { |a| a["id"] == account.id }["balance"]
      assert_equal 950.0, after
    ensure
      ActionController::Base.perform_caching = old_caching
      Rails.cache = old_cache
    end
  end

  test "should get index" do
    @account.update!(user: users(:one))
    get accounts_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert(json["accounts"].any? { |a| a["id"] == @account.id })
    assert(json["accounts"].all? { |a| a.key?("name") && a.key?("iban") })
    # opening_balance must be a JSON number, not a string with a dot decimal separator
    assert(json["accounts"].all? { |a| a["opening_balance"].is_a?(Numeric) })
    owned = json["accounts"].find { |a| a["id"] == @account.id }
    assert_equal users(:one).id, owned["user_id"]
    assert_equal users(:one).name, owned["user"]["name"]
    assert_nil json["accounts"].find { |a| a["id"] == accounts(:cash).id }["user"]
  end

  test "index json includes last_activity_at per account (last operation/transfer date, opening_date as fallback)" do
    account = Account.create!(name: "Broker test", kind: "investment", opening_balance: 0, opening_date: Date.new(2026, 1, 1))
    type = Type.create!(name: "Versamento test")
    Movement.create!(to_account_id: account.id, amount: 100, type: type, user_id: @user.id, date: Date.new(2026, 5, 20))
    fresh = Account.create!(name: "Broker nuovo", kind: "investment", opening_balance: 5000, opening_date: Date.current)

    get accounts_path, headers: @headers, as: :json
    assert_response :success
    rows = JSON.parse(response.body)["accounts"]
    assert_equal "2026-05-20", rows.find { |a| a["id"] == account.id }["last_activity_at"]
    # no operations/transfers: the opening balance date is the last activity
    assert_equal Date.current.iso8601, rows.find { |a| a["id"] == fresh.id }["last_activity_at"]
  end

  test "summary json includes last_activity_at per account" do
    account = accounts(:one)
    get summary_accounts_path, headers: @headers, as: :json
    assert_response :success
    row = JSON.parse(response.body)["accounts"].find { |a| a["id"] == account.id }
    assert row.key?("last_activity_at")
  end

  test "summary json includes totals_by_kind with the sum of balances per kind" do
    create_summary_fixtures

    get summary_accounts_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    totals = json["totals_by_kind"]
    assert %w[bank cash investment].all? { |k| totals.key?(k) }, "totals_by_kind must always expose all kind keys"

    assert_equal 950.0, totals["bank"]
    assert_equal 200.0, totals["cash"]
    assert_equal 5000.0, totals["investment"]
    assert_equal 6150.0, json["total_balance"]
    assert_equal totals.values.sum, json["total_balance"]
  end

  test "summary totals_by_kind reports 0 for a kind without accounts" do
    assert_equal 0, Account.where(kind: "investment").count

    get summary_accounts_path, headers: @headers, as: :json
    assert_response :success
    totals = JSON.parse(response.body)["totals_by_kind"]
    assert_equal 0, totals["investment"]
  end

  test "summary returns 401 without auth token" do
    get summary_accounts_path, as: :json
    assert_response :unauthorized
  end

  test "summary with account_ids returns rows and totals only for the selected accounts" do
    bank, cash, = create_summary_fixtures

    get summary_accounts_path(account_ids: "#{bank.id},#{cash.id}"), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal [bank.id, cash.id].sort, json["accounts"].map { |a| a["id"] }.sort
    assert_equal 950.0, json["totals_by_kind"]["bank"]
    assert_equal 200.0, json["totals_by_kind"]["cash"]
    assert_equal 0, json["totals_by_kind"]["investment"]
    assert_equal 200.0, json["cash_balance"]
    assert_equal 1150.0, json["total_balance"]
  end

  test "summary with numeric but nonexistent account_ids returns 200 with empty rows and zero totals" do
    get summary_accounts_path(account_ids: "999999"), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_empty json["accounts"]
    assert_equal 0, json["total_balance"]
    assert_equal 0, json["totals_by_kind"]["bank"]
  end

  test "summary account_ids ignores non-numeric entries when at least one id is valid" do
    account = accounts(:one)
    get summary_accounts_path(account_ids: "#{account.id},xyz"), headers: @headers, as: :json
    assert_response :success
    ids = JSON.parse(response.body)["accounts"].map { |a| a["id"] }
    assert_equal [account.id], ids
  end

  test "summary with only invalid account_ids returns 422 with a JSON error" do
    get summary_accounts_path(account_ids: "abc"), headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_equal "application/json", response.media_type
    assert_equal "account_ids must contain at least one valid id", JSON.parse(response.body)["error"]
  end

  test "index paginates with 30 per page by default and exposes total" do
    35.times { |i| Account.create!(name: "Conto #{i}") }
    get accounts_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json["page"]
    assert_equal 30, json["per_page"]
    assert_equal 30, json["accounts"].size
    assert_equal Account.count, json["total"]

    get accounts_path(page: 2), headers: @headers, as: :json
    json2 = JSON.parse(response.body)
    assert_equal 2, json2["page"]
    assert_equal json["total"] - 30, json2["accounts"].size
  end

  test "should create account with iban" do
    assert_difference("Account.count") do
      post accounts_path, params: { account: { name: "Carta Amex", iban: "IT02L0542811101000000000010" } }, headers: @headers, as: :json
    end
    assert_response :created
    json = JSON.parse(response.body)
    assert_equal "Carta Amex", json["name"]
    assert_equal "IT02L0542811101000000000010", json["iban"]
  end

  test "create without iban is allowed" do
    post accounts_path, params: { account: { name: "Contanti" } }, headers: @headers, as: :json
    assert_response :created
    assert_nil JSON.parse(response.body)["iban"]
  end

  test "description is optional and returned in the JSON" do
    post accounts_path, params: { account: { name: "Conto note", description: "Conto per le spese comuni" } }, headers: @headers, as: :json
    assert_response :created
    assert_equal "Conto per le spese comuni", JSON.parse(response.body)["description"]

    post accounts_path, params: { account: { name: "Senza descrizione" } }, headers: @headers, as: :json
    assert_response :created
    assert_nil JSON.parse(response.body)["description"]
  end

  test "create with duplicate name returns 422" do
    assert_no_difference("Account.count") do
      post accounts_path, params: { account: { name: @account.name.upcase } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
  end

  test "create with any iban string (even empty or duplicate) is accepted" do
    assert_difference("Account.count", 3) do
      post accounts_path, params: { account: { name: "Conto A", iban: "non un iban" } }, headers: @headers, as: :json
      assert_response :created
      post accounts_path, params: { account: { name: "Conto B", iban: @account.iban } }, headers: @headers, as: :json
      assert_response :created
      post accounts_path, params: { account: { name: "Conto C", iban: "" } }, headers: @headers, as: :json
      assert_response :created
    end
  end

  test "create without name returns 422" do
    assert_no_difference("Account.count") do
      post accounts_path, params: { account: { iban: "IT02L0542811101000000000010" } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
  end

  test "should show account" do
    get account_path(@account), headers: @headers, as: :json
    assert_response :success
    assert_equal @account.iban, JSON.parse(response.body)["iban"]
  end

  test "should update account" do
    patch account_path(@account), params: { account: { name: "Nuovo nome", iban: "IT02L0542811101000000000011" } }, headers: @headers, as: :json
    assert_response :success
    @account.reload
    assert_equal "Nuovo nome", @account.name
    assert_equal "IT02L0542811101000000000011", @account.iban
  end

  test "should destroy account, turn linked movements into orphans and touch them so caches/broadcasts refresh" do
    op = Movement.create!(from_account: @account, type: types(:one), user: @user, amount: 10, date: Date.new(2026, 3, 15))
    old_updated_at = op.updated_at
    # travel forward so updated_at (second precision in the DB) is always greater
    travel_to(1.minute.from_now) do
      assert_difference("Account.count", -1) do
        delete account_path(@account), headers: @headers, as: :json
      end
      assert_response :no_content
    end
    assert_nil op.reload.account_id
    assert op.reload.orphan?
    assert_equal "-", op.reload.sign # the direction survives as stored sign
    assert op.updated_at > old_updated_at
  end

  test "index returns 401 without auth token" do
    get accounts_path, as: :json
    assert_response :unauthorized
  end

  test "create returns 401 without auth token" do
    post accounts_path, params: { account: { name: "X" } }, as: :json
    assert_response :unauthorized
  end
  test "create with cash returns cash in JSON" do
    post accounts_path, params: { account: { name: "Contanti", kind: "cash" } }, headers: @headers, as: :json
    assert_response :created
    assert_equal "cash", JSON.parse(response.body)["kind"]
  end

  test "cash defaults to false when not sent" do
    post accounts_path, params: { account: { name: "Solo nome" } }, headers: @headers, as: :json
    assert_response :created
    assert_equal "bank", JSON.parse(response.body)["kind"]
  end

  test "update can toggle cash" do
    patch account_path(@account), params: { account: { kind: "cash" } }, headers: @headers, as: :json
    assert_response :success
    assert_equal true, @account.reload.cash?
    assert_equal "cash", JSON.parse(response.body)["kind"]
  end

  test "index includes the cash flag for every account" do
    get accounts_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)["accounts"]
    assert json.any?
    assert(json.all? { |a| a.key?("kind") })
  end

  test "balance endpoint returns the balance as of a date" do
    @account.update!(opening_balance: 1000, opening_date: Date.new(2027, 1, 1))
    get balance_account_path(@account), params: { as_of: "2027-01-05" }, headers: @headers, as: :json
    assert_response :success
    assert_equal "application/json", response.media_type
    json = JSON.parse(response.body)
    assert_equal @account.id, json["account_id"]
    assert_equal "2027-01-05", json["as_of"]
    assert_equal 1000, json["balance"].to_f
  end

  test "balance endpoint defaults as_of to today" do
    @account.update!(opening_balance: 500, opening_date: Date.new(2027, 1, 1))
    travel_to Date.new(2027, 6, 1) do
      get balance_account_path(@account), headers: @headers, as: :json
      assert_response :success
      assert_equal "2027-06-01", JSON.parse(response.body)["as_of"]
      assert_equal 500, JSON.parse(response.body)["balance"].to_f
    end
  end

  test "balance endpoint excludes a transfer when except_transfer_id is given" do
    @account.update!(opening_balance: 1000, opening_date: Date.new(2027, 1, 1))
    t = Movement.create!(to_account: @account, amount: 50, date: Date.new(2027, 1, 6), user: @user, note: "aggiustamento")
    get balance_account_path(@account), params: { as_of: "2027-01-06" }, headers: @headers, as: :json
    assert_equal 1050, JSON.parse(response.body)["balance"].to_f
    get balance_account_path(@account), params: { as_of: "2027-01-06", except_transfer_id: t.id }, headers: @headers, as: :json
    assert_equal 1000, JSON.parse(response.body)["balance"].to_f
  end

  test "balance endpoint with an invalid as_of returns 422" do
    get balance_account_path(@account), params: { as_of: "non-una-data" }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_equal "application/json", response.media_type
    assert_equal "as_of must be a valid date", response.parsed_body["error"]
  end

  test "balance endpoint with a non-string as_of (array param) returns 422, not 500" do
    get balance_account_path(@account), params: { as_of: ["x"] }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_equal "as_of must be a valid date", response.parsed_body["error"]
  end

  test "balance endpoint on a missing account raises RecordNotFound (404 in production)" do
    assert_raises(ActiveRecord::RecordNotFound) do
      get balance_account_path(0), headers: @headers, as: :json
    end
  end

  test "balance endpoint requires authentication" do
    get balance_account_path(@account), as: :json
    assert_response :unauthorized
    assert_equal "Not Authorized", response.parsed_body["error"]
  end

  test "flows aggregates transfers between accounts by ordered pair, each counted once" do
    Account.destroy_all
    a = Account.create!(name: "Banca A", kind: "bank", opening_balance: 10_000, opening_date: Date.new(2026, 1, 1))
    b = Account.create!(name: "Contanti B", kind: "cash", opening_balance: 1000, opening_date: Date.new(2026, 1, 1))
    u = users(:one)
    Movement.create!(from_account: a, to_account: b, amount: 100, date: Date.new(2026, 3, 5), user: u, note: "t1")
    Movement.create!(from_account: a, to_account: b, amount: 50, date: Date.new(2026, 3, 6), user: u, note: "t2")
    Movement.create!(from_account: b, to_account: a, amount: 30, date: Date.new(2026, 3, 7), user: u, note: "t3")

    get flows_accounts_path(year: 2026, month: 3), headers: @headers, as: :json
    assert_response :success
    between = JSON.parse(response.body)["between_accounts"]
    assert_equal 2, between.size
    assert_equal 150.0, between.find { |r| r["from_id"] == a.id && r["to_id"] == b.id }["amount"]
    assert_equal 30.0, between.find { |r| r["from_id"] == b.id && r["to_id"] == a.id }["amount"]
  end

  test "flows per_account counts operations and transfers in and out, adjustments included" do
    Account.destroy_all
    a = Account.create!(name: "Banca A", kind: "bank", opening_balance: 10_000, opening_date: Date.new(2026, 1, 1))
    b = Account.create!(name: "Broker B", kind: "investment", opening_balance: 0, opening_date: Date.new(2026, 1, 1), allow_negative: true)
    u = users(:one)
    type = Type.create!(name: "Stipendio")
    Movement.create!(to_account_id: a.id, amount: 1000, type_id: type.id, user_id: u.id, date: Date.new(2026, 3, 1))
    Movement.create!(from_account_id: a.id, amount: 200, type_id: type.id, user_id: u.id, date: Date.new(2026, 3, 2))
    Movement.create!(from_account: a, to_account: b, amount: 300, date: Date.new(2026, 3, 5), user: u, note: "giro")
    Movement.create!(from_account: nil, to_account: b, amount: 70, date: Date.new(2026, 3, 6), user: u, note: "adj in")

    get flows_accounts_path(year: 2026, month: 3), headers: @headers, as: :json
    assert_response :success
    json = response.parsed_body
    per = json["per_account"]
    ra = per.find { |r| r["account_id"] == a.id }
    assert_equal 1000.0, ra["in"]
    assert_equal 500.0, ra["out"]
    # current balance: opening 10000 + 1000 in - 200 out - 300 transferred out
    assert_equal 10_500.0, ra["balance"]
    rb = per.find { |r| r["account_id"] == b.id }
    assert_equal 370.0, rb["in"]
    assert_equal 0, rb["out"]
    assert_equal 370.0, rb["balance"]
    assert_equal 1, json["between_accounts"].size
  end

  test "flows filters by period: single month vs whole year" do
    Account.destroy_all
    a = Account.create!(name: "Banca A", kind: "bank", opening_balance: 10_000, opening_date: Date.new(2026, 1, 1))
    b = Account.create!(name: "Contanti B", kind: "cash", opening_balance: 1000, opening_date: Date.new(2026, 1, 1))
    u = users(:one)
    Movement.create!(from_account: a, to_account: b, amount: 100, date: Date.new(2026, 3, 5), user: u, note: "marzo")
    Movement.create!(from_account: a, to_account: b, amount: 40, date: Date.new(2026, 7, 5), user: u, note: "luglio")

    get flows_accounts_path(year: 2026, month: 3), headers: @headers, as: :json
    assert_equal 100.0, JSON.parse(response.body)["between_accounts"].first["amount"]

    get flows_accounts_path(year: 2026), headers: @headers, as: :json
    assert_equal 140.0, JSON.parse(response.body)["between_accounts"].first["amount"]
  end

  test "flows with invalid period params returns 422 with a JSON error" do
    get flows_accounts_path(year: "abc"), headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_equal "application/json", response.media_type
    assert JSON.parse(response.body)["error"].present?

    get flows_accounts_path(year: 2026, month: 13), headers: @headers, as: :json
    assert_response :unprocessable_content

    # same format and range rules as period_summary
    get flows_accounts_path(year: 99_999), headers: @headers, as: :json
    assert_response :unprocessable_content

    get flows_accounts_path(year: 2026, month: "abc"), headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "flows returns 401 without auth token" do
    get flows_accounts_path(year: 2026), as: :json
    assert_response :unauthorized
  end

  test "flows filters per_account by period too" do
    Account.destroy_all
    a = Account.create!(name: "Banca A", kind: "bank", opening_balance: 10_000, opening_date: Date.new(2026, 1, 1))
    u = users(:one)
    type = Type.create!(name: "Spesa")
    Movement.create!(from_account_id: a.id, amount: 100, type_id: type.id, user_id: u.id, date: Date.new(2026, 3, 5))
    Movement.create!(from_account_id: a.id, amount: 40, type_id: type.id, user_id: u.id, date: Date.new(2026, 7, 5))

    get flows_accounts_path(year: 2026, month: 3), headers: @headers, as: :json
    ra = response.parsed_body["per_account"].find { |r| r["account_id"] == a.id }
    assert_equal 100.0, ra["out"]

    get flows_accounts_path(year: 2026), headers: @headers, as: :json
    ra = response.parsed_body["per_account"].find { |r| r["account_id"] == a.id }
    assert_equal 140.0, ra["out"]
  end

  test "flows counts outgoing adjustments in per_account but not in between_accounts" do
    Account.destroy_all
    a = Account.create!(name: "Banca A", kind: "bank", opening_balance: 10_000, opening_date: Date.new(2026, 1, 1))
    u = users(:one)
    Movement.create!(from_account: a, to_account: nil, amount: 25, date: Date.new(2026, 3, 5), user: u, note: "adj out")

    get flows_accounts_path(year: 2026, month: 3), headers: @headers, as: :json
    assert_response :success
    json = response.parsed_body
    ra = json["per_account"].find { |r| r["account_id"] == a.id }
    assert_equal 25.0, ra["out"]
    assert_empty json["between_accounts"]
  end

  test "flows ignores operations without an account" do
    Account.destroy_all
    a = Account.create!(name: "Banca A", kind: "bank", opening_balance: 10_000, opening_date: Date.new(2026, 1, 1))
    u = users(:one)
    type = Type.create!(name: "Spesa")
    Movement.create!(from_account_id: a.id, amount: 100, type_id: type.id, user_id: u.id, date: Date.new(2026, 3, 5))
    # orphan operation: both sides nil, the direction lives in the stored sign
    Movement.create!(from_account: nil, to_account: nil, sign: "-", amount: 999, type_id: type.id, user_id: u.id, date: Date.new(2026, 3, 6))

    get flows_accounts_path(year: 2026, month: 3), headers: @headers, as: :json
    ra = response.parsed_body["per_account"].find { |r| r["account_id"] == a.id }
    assert_equal 100.0, ra["out"]
  end

  test "flows returns the available years and zero totals for an empty period" do
    Account.destroy_all
    a = Account.create!(name: "Banca A", kind: "bank", opening_balance: 10_000, opening_date: Date.new(2026, 1, 1))
    u = users(:one)
    type = Type.create!(name: "Spesa")
    Movement.create!(from_account_id: a.id, amount: 100, type_id: type.id, user_id: u.id, date: Date.new(2026, 3, 5))

    get flows_accounts_path(year: 2026), headers: @headers, as: :json
    assert_response :success
    assert_includes response.parsed_body["years"], 2026

    get flows_accounts_path(year: 2025), headers: @headers, as: :json
    assert_response :success
    json = response.parsed_body
    assert_empty json["between_accounts"]
    assert(json["per_account"].all? { |r| r["in"].zero? && r["out"].zero? })
  end

  test "flows defaults to the current year when the year param is missing" do
    travel_to Date.new(2026, 6, 15) do
      get flows_accounts_path, headers: @headers, as: :json
      assert_response :success
      assert_equal 2026, response.parsed_body["year"]
      assert_nil response.parsed_body["month"]
    end
  end

  private

  def create_summary_fixtures
    Account.destroy_all
    bank = Account.create!(name: "Banca test", kind: "bank", opening_balance: 1000, opening_date: Date.new(2026, 1, 1))
    cash = Account.create!(name: "Contanti test", kind: "cash", opening_balance: 200, opening_date: Date.new(2026, 1, 1))
    broker = Account.create!(name: "Broker test", kind: "investment", opening_balance: 5000, opening_date: Date.new(2026, 1, 1))
    type = Type.create!(name: "Spesa test")
    Movement.create!(from_account_id: bank.id, amount: 50, type_id: type.id, user_id: @user.id, date: Date.new(2026, 6, 10))
    [bank, cash, broker]
  end
end
