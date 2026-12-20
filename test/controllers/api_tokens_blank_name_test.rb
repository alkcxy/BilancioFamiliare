require "test_helper"

class ApiTokensBlankNameTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  test "create with blank name returns a clear 422, not a 500" do
    post api_tokens_path, params: { name: "", scopes: ["types:read"] }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_equal ["inserisci un nome per il token"], JSON.parse(response.body)["name"]
  end

  test "create with missing name key returns a clear 422" do
    post api_tokens_path, params: { scopes: ["types:read"] }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_equal ["inserisci un nome per il token"], JSON.parse(response.body)["name"]
  end

  test "create with null name returns a clear 422" do
    post api_tokens_path, params: { name: nil, scopes: ["types:read"] }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_equal ["inserisci un nome per il token"], JSON.parse(response.body)["name"]
  end

  test "create with a whitespace-only name returns a clear 422" do
    post api_tokens_path, params: { name: "   ", scopes: ["types:read"] }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "create with a valid name still works" do
    post api_tokens_path, params: { name: "Mistral", scopes: ["types:read"] }, headers: @headers, as: :json
    assert_response :created
    assert_equal "Mistral", JSON.parse(response.body)["name"]
  end
end
