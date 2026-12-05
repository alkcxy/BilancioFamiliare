require 'test_helper'

class AccountsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @account = accounts(:one)
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  test "should get index" do
    get accounts_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert json.any? { |a| a['id'] == @account.id }
    assert json.all? { |a| a.key?('name') && a.key?('kind') }
  end

  test "should create account" do
    assert_difference('Account.count') do
      post accounts_path, params: { account: { name: "Carta Amex", kind: "card" } }, headers: @headers, as: :json
    end
    assert_response :created
    json = JSON.parse(response.body)
    assert_equal "Carta Amex", json['name']
    assert_equal "card", json['kind']
  end

  test "create defaults kind to other" do
    post accounts_path, params: { account: { name: "Contanti" } }, headers: @headers, as: :json
    assert_response :created
    assert_equal "other", JSON.parse(response.body)['kind']
  end

  test "create with duplicate name returns 422" do
    assert_no_difference('Account.count') do
      post accounts_path, params: { account: { name: @account.name.upcase, kind: "bank" } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
  end

  test "create without name returns 422" do
    assert_no_difference('Account.count') do
      post accounts_path, params: { account: { kind: "bank" } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
  end

  test "create with unknown kind returns 422" do
    post accounts_path, params: { account: { name: "X", kind: "alien" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "should show account" do
    get account_path(@account), headers: @headers, as: :json
    assert_response :success
    assert_equal @account.name, JSON.parse(response.body)['name']
  end

  test "should update account" do
    patch account_path(@account), params: { account: { name: "Nuovo nome", kind: "cash" } }, headers: @headers, as: :json
    assert_response :success
    @account.reload
    assert_equal "Nuovo nome", @account.name
    assert_equal "cash", @account.kind
  end

  test "should destroy account and nullify linked operations" do
    op = operations(:one)
    op.update_column(:account_id, @account.id)
    assert_difference('Account.count', -1) do
      delete account_path(@account), headers: @headers, as: :json
    end
    assert_response :no_content
    assert_nil op.reload.account_id
  end

  test "index returns 401 without auth token" do
    get accounts_path, as: :json
    assert_response :unauthorized
  end

  test "create returns 401 without auth token" do
    post accounts_path, params: { account: { name: "X" } }, as: :json
    assert_response :unauthorized
  end
end
