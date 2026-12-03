require 'test_helper'

class ApiWriteScopesTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    _r, @w_token = ApiToken.create_with_token!(@user, name: "w", scopes: ["withdrawals:create"])
    _r, @t_token = ApiToken.create_with_token!(@user, name: "t", scopes: ["types:create"])
    _r, @r_token = ApiToken.create_with_token!(@user, name: "r", scopes: ["types:read"])
    @w_headers = { authorization: "Bearer #{@w_token}" }
    @t_headers = { authorization: "Bearer #{@t_token}" }
    @r_headers = { authorization: "Bearer #{@r_token}" }
  end

  test "withdrawals:create allows POST /withdrawals.json and defaults user to the token user" do
    assert_difference('Withdrawal.count') do
      post withdrawals_path, params: { withdrawal: { amount: 100, date: Date.current } }, headers: @w_headers, as: :json
    end
    assert_response :created
    assert_equal @user.id, Withdrawal.order(:id).last.user_id
  end

  test "without withdrawals:create, POST /withdrawals.json is 403" do
    assert_no_difference('Withdrawal.count') do
      post withdrawals_path, params: { withdrawal: { amount: 100, date: Date.current } }, headers: @r_headers, as: :json
    end
    assert_response :forbidden
  end

  test "types:create allows POST /types.json" do
    assert_difference('Type.count') do
      post types_path, params: { type: { name: "AI Cat" } }, headers: @t_headers, as: :json
    end
    assert_response :created
  end

  test "without types:create, POST /types.json is 403" do
    assert_no_difference('Type.count') do
      post types_path, params: { type: { name: "X" } }, headers: @r_headers, as: :json
    end
    assert_response :forbidden
  end

  test "session JWT keeps write access without scopes" do
    post withdrawals_path, params: { withdrawal: { amount: 100, date: Date.current, user_id: @user.id } }, headers: auth_headers(@user), as: :json
    assert_response :created
    post types_path, params: { type: { name: "JWT Cat" } }, headers: auth_headers(@user), as: :json
    assert_response :created
  end
end
