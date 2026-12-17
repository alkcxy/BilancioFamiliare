require "test_helper"

class ApiWriteScopesTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    _r, @w_token = ApiToken.create_with_token!(@user, name: "w", scopes: ["withdrawals:create"])
    _r, @t_token = ApiToken.create_with_token!(@user, name: "t", scopes: ["types:create"])
    _r, @r_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["types:read", "users:read"])
    @w_headers = { authorization: "Bearer #{@w_token}" }
    @t_headers = { authorization: "Bearer #{@t_token}" }
    @r_headers = { authorization: "Bearer #{@r_token}" }
  end

  test "withdrawals:create allows POST /withdrawals.json and defaults user to the token user" do
    assert_difference("Withdrawal.count") do
      post withdrawals_path, params: { withdrawal: { amount: 100, date: Date.current } }, headers: @w_headers, as: :json
    end
    assert_response :created
    assert_equal @user.id, Withdrawal.order(:id).last.user_id
  end

  test "without withdrawals:create, POST /withdrawals.json is 403" do
    assert_no_difference("Withdrawal.count") do
      post withdrawals_path, params: { withdrawal: { amount: 100, date: Date.current } }, headers: @r_headers, as: :json
    end
    assert_response :forbidden
  end

  test "without withdrawals:read, GET /withdrawals/income_candidates.json is 403" do
    get income_candidates_withdrawals_path(user_id: @user.id, account_id: accounts(:one).id, amount: 100), headers: @t_headers, as: :json
    assert_response :forbidden
    assert_equal "application/json", response.media_type
  end

  test "types:create allows POST /types.json" do
    assert_difference("Type.count") do
      post types_path, params: { type: { name: "AI Cat" } }, headers: @t_headers, as: :json
    end
    assert_response :created
  end

  test "without types:create, POST /types.json is 403" do
    assert_no_difference("Type.count") do
      post types_path, params: { type: { name: "X" } }, headers: @r_headers, as: :json
    end
    assert_response :forbidden
  end

  test "session JWT keeps write access without scopes" do
    post withdrawals_path, params: { withdrawal: { amount: 100, date: Date.current, user_id: @user.id, account_id: accounts(:one).id } }, headers: auth_headers(@user), as: :json
    assert_response :created
    post types_path, params: { type: { name: "JWT Cat" } }, headers: auth_headers(@user), as: :json
    assert_response :created
  end

  test "an API token cannot create or manage API tokens (no scope escalation)" do
    post api_tokens_path, params: { name: "escalation", scopes: ["operations:create", "withdrawals:create", "types:create"] }, headers: @r_headers, as: :json
    assert_response :forbidden
    assert_equal 3, @user.api_tokens.count # only the setup tokens, no escalation

    get api_tokens_path, headers: @r_headers, as: :json
    assert_response :forbidden
  end

  test "an API token cannot mutate users, operations, types or withdrawals" do
    op = Operation.create!(amount: 10, date: Date.current, sign: "-", type: types(:one), user: @user, account: accounts(:one))
    w = Withdrawal.create!(amount: 50, date: Date.current, user: @user, account: accounts(:one))
    t = Type.create!(name: "ToDelete")

    patch user_path(@user), params: { user: { name: "Hacked" } }, headers: @r_headers, as: :json
    assert_response :forbidden
    assert_not_equal "Hacked", @user.reload.name

    patch operation_path(op), params: { operation: { amount: 999 } }, headers: @r_headers, as: :json
    assert_response :forbidden

    delete type_path(t), headers: @r_headers, as: :json
    assert_response :forbidden
    assert Type.exists?(t.id)

    delete withdrawal_path(w), headers: @r_headers, as: :json
    assert_response :forbidden
    assert Withdrawal.exists?(w.id)
  end

  test "an API token cannot use bulk/extract/duplicates endpoints on operations" do
    post bulk_operations_path, params: { operations: [] }, headers: @r_headers, as: :json
    assert_response :forbidden
    post check_duplicates_operations_path, params: { rows: [] }, headers: @r_headers, as: :json
    assert_response :forbidden
  end

  test "operations:update allows PATCH but never DELETE; types:update and withdrawals:update likewise" do
    _r, upd_token = ApiToken.create_with_token!(@user, name: "upd", scopes: ["operations:update", "types:update", "withdrawals:update"])
    h = { authorization: "Bearer #{upd_token}" }
    op = Operation.create!(amount: 10, date: Date.current, sign: "-", type: types(:one), user: @user, account: accounts(:one))
    w = Withdrawal.create!(amount: 50, date: Date.current, user: @user, account: accounts(:one))
    t = Type.create!(name: "UpdCat")

    patch operation_path(op), params: { operation: { amount: 12 } }, headers: h, as: :json
    assert_response :success
    assert_equal 12, op.reload.amount.to_f

    patch type_path(t), params: { type: { description: "x" } }, headers: h, as: :json
    assert_response :success

    patch withdrawal_path(w), params: { withdrawal: { note: "nota" } }, headers: h, as: :json
    assert_response :success

    # destroy stays forbidden even with update scopes
    delete operation_path(op), headers: h, as: :json
    assert_response :forbidden
    delete type_path(t), headers: h, as: :json
    assert_response :forbidden
    delete withdrawal_path(w), headers: h, as: :json
    assert_response :forbidden
    assert Operation.exists?(op.id)

    # without the update scope: 403
    patch operation_path(op), params: { operation: { amount: 13 } }, headers: @r_headers, as: :json
    assert_response :forbidden
  end

  test "unauthenticated requests get 401 before any 404 id oracle" do
    get operation_path(999_999), as: :json
    assert_response :unauthorized
    get type_path(999_999), as: :json
    assert_response :unauthorized
    get withdrawal_path(999_999), as: :json
    assert_response :unauthorized
    get user_path(999_999), as: :json
    assert_response :unauthorized
  end

  test "users index never exposes password_digest, even to API tokens" do
    get users_path, headers: @r_headers, as: :json
    assert_response :success
    JSON.parse(response.body)["users"].each do |u|
      assert_not u.key?("password_digest"), "password_digest leaked for user #{u['id']}"
    end
  end

  test "API tokens cannot reassign user_id on withdrawals or operations" do
    _r, t = ApiToken.create_with_token!(@user, name: "w2", scopes: ["withdrawals:create", "operations:update"])
    h = { authorization: "Bearer #{t}" }

    post withdrawals_path, params: { withdrawal: { amount: 100, date: Date.current, user_id: users(:two).id } }, headers: h, as: :json
    assert_response :created
    assert_equal @user.id, Withdrawal.order(:id).last.user_id

    op = Operation.create!(amount: 10, date: Date.current, sign: "-", type: types(:one), user: @user, account: accounts(:one))
    patch operation_path(op), params: { operation: { amount: 12, user_id: users(:two).id } }, headers: h, as: :json
    assert_response :success
    assert_equal @user.id, op.reload.user_id
  end

  test "without accounts:read, GET /accounts/:id/balance.json is 403" do
    get balance_account_path(accounts(:one)), headers: @t_headers, as: :json
    assert_response :forbidden
    assert_equal "application/json", response.media_type
  end

  test "with accounts:read, GET /accounts/:id/balance.json is 200 with the balance" do
    _r, t = ApiToken.create_with_token!(@user, name: "ar", scopes: ["accounts:read"])
    h = { authorization: "Bearer #{t}" }
    get balance_account_path(accounts(:one)), params: { as_of: "2027-01-05" }, headers: h, as: :json
    assert_response :success
    json = response.parsed_body
    assert_equal accounts(:one).id, json["account_id"]
    assert_equal "2027-01-05", json["as_of"]
    assert json["balance"].is_a?(Numeric)
  end
end
