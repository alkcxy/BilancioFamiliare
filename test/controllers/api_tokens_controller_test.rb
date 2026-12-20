require "test_helper"

class ApiTokensControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  test "create returns the plain token once, never the digest" do
    assert_difference("ApiToken.count") do
      post api_tokens_path, params: { name: "Mistral" }, headers: @headers, as: :json
    end
    assert_response :created
    json = JSON.parse(response.body)
    assert json["token"].present?
    assert_equal "Mistral", json["name"]
    assert_not json.key?("token_digest")
  end

  test "index lists own tokens without token or digest" do
    ApiToken.create_with_token!(@user, name: "old")
    get api_tokens_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert_equal "old", json[0]["name"]
    assert_not json[0].key?("token")
    assert_not json[0].key?("token_digest")
  end

  test "destroy revokes the token" do
    record, token = ApiToken.create_with_token!(@user, name: "x")
    delete api_token_path(record), headers: @headers, as: :json
    assert_response :no_content
    assert record.reload.revoked?
    assert_nil ApiToken.authenticate_by_token(token)
  end

  test "destroy revokes even a token whose stored scopes are outdated/invalid" do
    record, = ApiToken.create_with_token!(@user, name: "old")
    record.update_column(:scopes, ["expenses:create"]) # scope rinominato dopo il salvataggio
    delete api_token_path(record), headers: @headers, as: :json
    assert_response :no_content
    assert record.reload.revoked?
  end

  test "cannot list or revoke another user's token" do
    other, = ApiToken.create_with_token!(users(:two), name: "other")
    get api_tokens_path, headers: @headers, as: :json
    assert_not_includes JSON.parse(response.body).map { |t| t["id"] }, other.id

    delete api_token_path(other), headers: @headers, as: :json
    assert_response :not_found
    assert_not other.reload.revoked?
  end

  test "requires authorization" do
    post api_tokens_path, params: { name: "x" }, as: :json
    assert_response :unauthorized
  end

  test "create accepts scopes and defaults to read-only" do
    post api_tokens_path, params: { name: "scrittura", scopes: ["operations:create"] }, headers: @headers, as: :json
    assert_response :created
    assert_equal ["operations:create"], JSON.parse(response.body)["scopes"]

    post api_tokens_path, params: { name: "default" }, headers: @headers, as: :json
    assert_equal %w[types:read users:read operations:read], JSON.parse(response.body)["scopes"]
  end

  test "create rejects unknown scopes with 422" do
    post api_tokens_path, params: { name: "x", scopes: ["admin:all"] }, headers: @headers, as: :json
    assert_response :unprocessable_content

    post api_tokens_path, params: { name: "x", scopes: ["withdrawals:create"] }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "create with non-array or empty scopes returns 422, not 500" do
    post api_tokens_path, params: { name: "x", scopes: "operations:create" }, headers: @headers, as: :json
    assert_response :unprocessable_content

    post api_tokens_path, params: { name: "x", scopes: [] }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "index includes scopes" do
    ApiToken.create_with_token!(@user, name: "old", scopes: ["types:read"])
    get api_tokens_path, headers: @headers, as: :json
    assert_equal ["types:read"], JSON.parse(response.body)[0]["scopes"]
  end
end

class ApiTokensControllerExpiryTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  test "create accepts expires_at and returns it in index too" do
    post api_tokens_path, params: { name: "t", scopes: ["types:read"], expires_at: "2027-01-31" }, headers: @headers, as: :json
    assert_response :created
    assert JSON.parse(response.body)["expires_at"].present?

    get api_tokens_path, headers: @headers, as: :json
    assert_response :success
    assert JSON.parse(response.body).first["expires_at"].present?
  end

  test "create without expires_at stores nil (never expires)" do
    post api_tokens_path, params: { name: "t", scopes: ["types:read"] }, headers: @headers, as: :json
    assert_response :created
    assert_nil JSON.parse(response.body)["expires_at"]
  end

  test "create rejects an unparsable expires_at" do
    post api_tokens_path, params: { name: "t", scopes: ["types:read"], expires_at: "non-data" }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "create rejects a past expires_at" do
    post api_tokens_path, params: { name: "t", scopes: ["types:read"], expires_at: "2020-01-01" }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end
end
