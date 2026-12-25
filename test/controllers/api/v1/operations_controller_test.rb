require "test_helper"

class ApiV1OperationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @type = Type.create!(name: "SpesaAI")
    @record, @token = ApiToken.create_with_token!(@user, name: "ai", scopes: ["operations:create", "types:read", "operations:read"])
    @headers = { authorization: "Bearer #{@token}" }
  end

  test "creates an expense with a minimal payload: type by name, defaults for date/sign/user" do
    assert_difference("Movement.count") do
      post "/api/v1/operations", params: { account: accounts(:one).name, amount: 12.5, type: @type.name }, headers: @headers, as: :json
    end
    assert_response :created
    op = Movement.order(:id).last
    assert_equal 12.5, op.amount.to_f
    assert_equal "-", op.sign
    assert_equal Date.current, op.date
    assert_equal @user.id, op.user_id
    assert_equal @type.id, op.type_id
    json = JSON.parse(response.body)
    assert_equal op.id, json["id"]
    assert_equal @type.name, json["type"]["name"]
  end

  test "parses amount strings like '12,50' and '€ 12.50' and type by id" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: "€ 12,50", type: @type.id, note: "Bar" }, headers: @headers, as: :json
    assert_response :created
    op = Movement.order(:id).last
    assert_equal 12.5, op.amount.to_f
    assert_equal "Bar", op.note
  end

  test "resolves user by name, defaults to the token user" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name, user: users(:two).name }, headers: @headers, as: :json
    assert_response :created
    assert_equal users(:two).id, Movement.order(:id).last.user_id
  end

  test "accepts a session JWT too" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: auth_headers(@user), as: :json
    assert_response :created
  end

  test "422 with the list of valid type names when type is missing" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5 }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_includes JSON.parse(response.body)["type"].first, @type.name
  end

  test "422 when type name does not exist" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: "NonEsiste" }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "422 when type is disabled" do
    Type.create!(name: "Vecchia", disabled: true)
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: "Vecchia" }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "422 when amount is invalid" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: "abc", type: @type.name }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "422 when user does not exist" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name, user: "Sconosciuto" }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "422 when date is invalid" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name, date: "non-una-data" }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "422 when sign is invalid" do
    post "/api/v1/operations", params: { amount: 5, type: @type.name, sign: "x" }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_includes JSON.parse(response.body)["sign"].first, "deve essere"
  end

  test "422 when account does not exist" do
    post "/api/v1/operations", params: { amount: 5, type: @type.name, account: "ContoInesistente" }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_includes JSON.parse(response.body)["account"].first, "non trovato"
  end

  test "401 without token, with unknown token, with revoked token" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name }, as: :json
    assert_response :unauthorized

    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: { authorization: "Bearer nope" }, as: :json
    assert_response :unauthorized

    @record.revoke!
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: @headers, as: :json
    assert_response :unauthorized
  end

  test "401 when the token user is blocked" do
    @user.update!(blocked: true)
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: @headers, as: :json
    assert_response :unauthorized
  end

  test "429 after the rate limit" do
    Api::V1::OperationsController.stub(:throttled?, true) do
      post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: @headers, as: :json
      assert_response 429
    end
  end

  test "403 when the token lacks the operations:create scope" do
    _, token = ApiToken.create_with_token!(@user, name: "reader", scopes: ["types:read"])
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: { authorization: "Bearer #{token}" }, as: :json
    assert_response :forbidden
  end

  test "read endpoints work with the matching scope and are 403 without it" do
    _r, read_token = ApiToken.create_with_token!(@user, name: "reader", scopes: ["types:read", "operations:read"])
    h = { authorization: "Bearer #{read_token}" }

    get types_path, headers: h, as: :json
    assert_response :success

    get operations_path, headers: h, as: :json
    assert_response :success

    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: h, as: :json
    assert_response :forbidden

    # session JWT keeps full access
    get types_path, headers: auth_headers(@user), as: :json
    assert_response :success
  end

  test "422 on zero or overflowing amounts instead of saving or 500" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 0, type: @type.name }, headers: @headers, as: :json
    assert_response :unprocessable_content

    post "/api/v1/operations", params: { account: accounts(:one).name, amount: "99999999999999999999", type: @type.name }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "a withdrawal_ids param is ignored, not a 500" do
    post "/api/v1/operations", params: { account: accounts(:one).name, amount: 5, type: @type.name, withdrawal_ids: { a: 1 } }, headers: @headers, as: :json
    assert_response :created
    assert_not JSON.parse(response.body).key?("withdrawals")
  end

  test "expense on the cash account is created normally" do
    cash = accounts(:cash)
    post "/api/v1/operations", params: { amount: 30, type: @type.name, account: cash.name }, headers: @headers, as: :json
    assert_response :created
    op = Movement.order(:id).last
    assert_equal cash.id, op.account_id
  end

  test "income on the cash account is created normally" do
    cash = accounts(:cash)
    post "/api/v1/operations", params: { amount: 50, type: @type.name, sign: "+", account: cash.id }, headers: @headers, as: :json
    assert_response :created
    assert_equal cash.id, Movement.order(:id).last.account_id
  end

  test "create without account makes an orphan movement that keeps the sign" do
    assert_difference("Movement.count") do
      post "/api/v1/operations", params: { amount: 15, type: @type.name, sign: "-" }, headers: @headers, as: :json
    end
    assert_response :created
    op = Movement.order(:id).last
    assert op.orphan?
    assert_equal "-", op.sign
    assert_nil op.account_id
    json = JSON.parse(response.body)
    assert_equal "-", json["sign"]
    assert_nil json["account"]
  end
end
