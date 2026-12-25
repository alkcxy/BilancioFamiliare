require "test_helper"

class ApiTokenScopeMapTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @bank = accounts(:one)
    @cash = accounts(:cash)
    @bank.update!(opening_balance: 1000, opening_date: Date.new(2027, 1, 1))
    @cash.update!(opening_balance: 0, opening_date: Date.new(2027, 1, 1))
    _r, @full_token = ApiToken.create_with_token!(@user, name: "full", scopes: %w[transfers:read transfers:create transfers:update accounts:read accounts:create accounts:update operations:read operations:create operations:update])
    _r, @read_token = ApiToken.create_with_token!(@user, name: "read", scopes: %w[transfers:read accounts:read])
    _r, @no_scope_token = ApiToken.create_with_token!(@user, name: "none", scopes: ["types:read"])
    @full_headers = { authorization: "Bearer #{@full_token}" }
    @read_headers = { authorization: "Bearer #{@read_token}" }
    @none_headers = { authorization: "Bearer #{@no_scope_token}" }
    @transfer = Movement.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 1, 5), user: @user, note: "t1")
  end

  test "transfers:read allows GET /transfers.json and GET /transfers/:id.json" do
    get transfers_path, headers: @read_headers, as: :json
    assert_response :success
    assert_equal "application/json", response.media_type
    json = response.parsed_body
    assert(json["transfers"].any? { |t| t["id"] == @transfer.id })

    get transfer_path(@transfer), headers: @read_headers, as: :json
    assert_response :success
    assert_equal @transfer.id, response.parsed_body["id"]
  end

  test "without transfers:read, GET /transfers.json and /transfers/:id.json are 403 with JSON body" do
    get transfers_path, headers: @none_headers, as: :json
    assert_response :forbidden
    assert_equal "application/json", response.media_type
    assert_equal "Token missing required scope 'transfers:read'", response.parsed_body["error"]

    get transfer_path(@transfer), headers: @none_headers, as: :json
    assert_response :forbidden
  end

  test "transfers:create allows POST /transfers.json and honors the passed user_id, defaulting to the token user" do
    assert_difference("Movement.count") do
      post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 50, date: "2027-01-06", note: "via token", user_id: users(:two).id } }, headers: @full_headers, as: :json
    end
    assert_response :created
    assert_equal users(:two).id, Movement.order(:id).last.user_id

    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 30, date: "2027-01-07", note: "senza utente" } }, headers: @full_headers, as: :json
    assert_response :created
    assert_equal @user.id, Movement.order(:id).last.user_id
  end

  test "without transfers:create, POST /transfers.json is 403 and creates nothing" do
    assert_no_difference("Movement.count") do
      post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 50, date: "2027-01-06", note: "x" } }, headers: @read_headers, as: :json
    end
    assert_response :forbidden
    assert_equal "Token missing required scope 'transfers:create'", response.parsed_body["error"]
  end

  test "transfers:update allows PATCH /transfers/:id.json" do
    patch transfer_path(@transfer), params: { transfer: { amount: 120, note: "updated" } }, headers: @full_headers, as: :json
    assert_response :success
    assert_equal 120, @transfer.reload.amount.to_f
  end

  test "without transfers:update, PATCH /transfers/:id.json is 403 and changes nothing" do
    patch transfer_path(@transfer), params: { transfer: { amount: 999 } }, headers: @read_headers, as: :json
    assert_response :forbidden
    assert_not_equal 999, @transfer.reload.amount.to_f
  end

  test "DELETE /transfers/:id.json is always 403 for API tokens, even with all transfers scopes" do
    assert_no_difference("Movement.count") do
      delete transfer_path(@transfer), headers: @full_headers, as: :json
    end
    assert_response :forbidden
    assert_equal "Not allowed for API tokens", response.parsed_body["error"]
    assert Movement.exists?(@transfer.id)
  end

  test "accounts:read allows GET /accounts/summary.json and GET /accounts/:id/movements.json" do
    get summary_accounts_path, headers: @read_headers, as: :json
    assert_response :success
    assert_equal "application/json", response.media_type
    assert(response.parsed_body["accounts"].any? { |a| a["id"] == @bank.id })
    assert response.parsed_body["total_balance"].is_a?(Numeric)

    get movements_account_path(@bank), headers: @read_headers, as: :json
    assert_response :success
    movements = response.parsed_body["movements"]
    assert(movements.any? { |m| m["id"] == @transfer.id })
  end

  test "without accounts:read, summary and movements are 403" do
    get summary_accounts_path, headers: @none_headers, as: :json
    assert_response :forbidden
    assert_equal "Token missing required scope 'accounts:read'", response.parsed_body["error"]

    get movements_account_path(@bank), headers: @none_headers, as: :json
    assert_response :forbidden
  end

  test "DELETE on accounts, transfers and operations is always 403 for API tokens" do
    op = Movement.create!(from_account: @bank, to_account: nil, amount: 10, date: Date.new(2027, 1, 5), type: types(:one), user: @user)

    assert_no_difference("Account.count") do
      delete account_path(@cash), headers: @full_headers, as: :json
    end
    assert_response :forbidden
    assert Account.exists?(@cash.id)

    delete transfer_path(@transfer), headers: @full_headers, as: :json
    assert_response :forbidden
    assert Movement.exists?(@transfer.id)

    assert_no_difference("Movement.count") do
      delete operation_path(op), headers: @full_headers, as: :json
    end
    assert_response :forbidden
    assert Movement.exists?(op.id)
  end

  test "session JWT can still destroy accounts, transfers and operations (no regression)" do
    headers = auth_headers(@user)
    delete transfer_path(@transfer), headers: headers, as: :json
    assert_response :no_content
    assert_not Movement.exists?(@transfer.id)
  end

  test "accounts:read allows GET /accounts/flows.json" do
    get flows_accounts_path(year: 2027, month: 1), headers: @read_headers, as: :json
    assert_response :success
    assert_equal "application/json", response.media_type
    assert response.parsed_body.key?("between_accounts")
    assert response.parsed_body.key?("per_account")
  end

  test "without accounts:read, GET /accounts/flows.json is 403 with JSON body" do
    get flows_accounts_path(year: 2027, month: 1), headers: @none_headers, as: :json
    assert_response :forbidden
    assert_equal "application/json", response.media_type
    assert_equal "Token missing required scope 'accounts:read'", response.parsed_body["error"]
  end
end
