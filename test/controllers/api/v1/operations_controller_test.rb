require 'test_helper'

class Api::V1::OperationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @type = Type.create!(name: "SpesaAI")
    @record, @token = ApiToken.create_with_token!(@user, name: "ai", scopes: ["operations:create", "types:read", "operations:read"])
    @headers = { authorization: "Bearer #{@token}" }
  end

  test "creates an expense with a minimal payload: type by name, defaults for date/sign/user" do
    assert_difference('Operation.count') do
      post '/api/v1/operations', params: { account: accounts(:one).name, amount: 12.5, type: @type.name }, headers: @headers, as: :json
    end
    assert_response :created
    op = Operation.order(:id).last
    assert_equal 12.5, op.amount.to_f
    assert_equal '-', op.sign
    assert_equal Date.current, op.date
    assert_equal @user.id, op.user_id
    assert_equal @type.id, op.type_id
    json = JSON.parse(response.body)
    assert_equal op.id, json['id']
    assert_equal @type.name, json['type']['name']
  end

  test "parses amount strings like '12,50' and '€ 12.50' and type by id" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: "€ 12,50", type: @type.id, note: "Bar" }, headers: @headers, as: :json
    assert_response :created
    op = Operation.order(:id).last
    assert_equal 12.5, op.amount.to_f
    assert_equal "Bar", op.note
  end

  test "resolves user by name, defaults to the token user" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name, user: users(:two).name }, headers: @headers, as: :json
    assert_response :created
    assert_equal users(:two).id, Operation.order(:id).last.user_id
  end

  test "accepts a session JWT too" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: auth_headers(@user), as: :json
    assert_response :created
  end

  test "422 with the list of valid type names when type is missing" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5 }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_includes JSON.parse(response.body)['type'].first, @type.name
  end

  test "422 when type name does not exist" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: "NonEsiste" }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "422 when type is disabled" do
    disabled = Type.create!(name: "Vecchia", disabled: true)
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: "Vecchia" }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "422 when amount is invalid" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: "abc", type: @type.name }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "422 when user does not exist" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name, user: "Sconosciuto" }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "422 when date is invalid" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name, date: "non-una-data" }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "401 without token, with unknown token, with revoked token" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name }, as: :json
    assert_response :unauthorized

    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: { authorization: "Bearer nope" }, as: :json
    assert_response :unauthorized

    @record.revoke!
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: @headers, as: :json
    assert_response :unauthorized
  end

  test "401 when the token user is blocked" do
    @user.update!(blocked: true)
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: @headers, as: :json
    assert_response :unauthorized
  end

  test "429 after the rate limit" do
    Api::V1::OperationsController.stub(:throttled?, true) do
      post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: @headers, as: :json
      assert_response 429
    end
  end

  test "403 when the token lacks the operations:create scope" do
    record, token = ApiToken.create_with_token!(@user, name: "reader", scopes: ["types:read"])
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: { authorization: "Bearer #{token}" }, as: :json
    assert_response :forbidden
  end

  test "read endpoints work with the matching scope and are 403 without it" do
    _r, read_token = ApiToken.create_with_token!(@user, name: "reader", scopes: ["types:read", "operations:read"])
    h = { authorization: "Bearer #{read_token}" }

    get types_path, headers: h, as: :json
    assert_response :success

    get operations_path, headers: h, as: :json
    assert_response :success

    get withdrawals_path, headers: h, as: :json
    assert_response :forbidden

    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name }, headers: h, as: :json
    assert_response :forbidden

    # session JWT keeps full access
    get types_path, headers: auth_headers(@user), as: :json
    assert_response :success
  end

  test "422 on zero or overflowing amounts instead of saving or 500" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 0, type: @type.name }, headers: @headers, as: :json
    assert_response :unprocessable_content

    post '/api/v1/operations', params: { account: accounts(:one).name, amount: "99999999999999999999", type: @type.name }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "non-array withdrawal_ids does not crash with 500" do
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 5, type: @type.name, withdrawal_ids: { a: 1 } }, headers: @headers, as: :json
    assert_response :created
    assert_empty Operation.order(:id).last.withdrawal_ids
  end

  test "honours withdrawal_ids through the standard validation" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 30, type: @type.name, withdrawal_ids: [w.id] }, headers: @headers, as: :json
    assert_response :created
    assert_equal [w.id], Operation.order(:id).last.withdrawal_ids

    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 999, type: @type.name, withdrawal_ids: [w.id] }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "expense on the cash account auto-links open withdrawals FIFO" do
    reset_withdrawals!
    cash = accounts(:cash)
    w = Withdrawal.create!(amount: 100, date: Date.current, user: @user, account: accounts(:one))
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 30, type: @type.name, account: cash.name }, headers: @headers, as: :json
    assert_response :created
    op = Operation.order(:id).last
    assert_equal cash.id, op.account_id
    assert_equal [w.id], op.withdrawal_ids
  end

  test "expense on the cash account not covered by open withdrawals returns 422 and creates nothing" do
    reset_withdrawals!
    cash = accounts(:cash)
    w = Withdrawal.create!(amount: 20, date: Date.current, user: @user, account: accounts(:one))
    assert_no_difference('Operation.count') do
      assert_no_difference('OperationWithdrawal.count') do
        post '/api/v1/operations', params: { account: accounts(:one).name, amount: 70, type: @type.name, account: cash.id }, headers: @headers, as: :json
      end
    end
    assert_response :unprocessable_content
    assert_match(/coprono/, response.body)
    assert_equal 20, w.reload.remaining_amount.to_f
  end

  test "expense on a non-cash account does not auto-link withdrawals" do
    reset_withdrawals!
    bank = accounts(:one)
    Withdrawal.create!(amount: 500, date: Date.current, user: @user, account: accounts(:one))
    post '/api/v1/operations', params: { account: accounts(:one).name, amount: 30, type: @type.name, account: bank.name }, headers: @headers, as: :json
    assert_response :created
    assert_empty Operation.order(:id).last.withdrawal_ids
  end

  test "income on the cash account creates and links the auto withdrawal" do
    cash = accounts(:cash)
    assert_difference('Withdrawal.count', 1) do
      post '/api/v1/operations', params: { account: accounts(:one).name, amount: 50, type: @type.name, sign: '+', account: cash.id }, headers: @headers, as: :json
    end
    assert_response :created
    op = Operation.order(:id).last
    assert_equal cash.id, op.account_id
    assert_equal 1, op.reload.withdrawal_ids.size
  end

  private

  def reset_withdrawals!
    OperationWithdrawal.delete_all
    Withdrawal.delete_all
  end
end
