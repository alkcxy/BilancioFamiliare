require "test_helper"

class McpEndpointTest < ActionDispatch::IntegrationTest
  setup do
    host! "localhost" # the transport validates the Host header against loopback defaults
    @user = users(:one)
    @type = Type.create!(name: "SpesaMCP")
    @record, @token = ApiToken.create_with_token!(@user, name: "mcp", scopes: %w[operations:create types:read accounts:read])
    @headers = { authorization: "Bearer #{@token}" }
  end

  def rpc(method, params: {}, id: 1, headers: @headers, session: nil)
    payload = { jsonrpc: "2.0", method: method, params: params }
    payload[:id] = id unless id.nil?
    h = headers.merge("CONTENT_TYPE" => "application/json")
    h["Mcp-Session-Id"] = session if session
    post "/mcp", params: payload.to_json, headers: h
  end

  def initialize_params
    { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "test", version: "1.0" } }
  end

  # Full legacy handshake: initialize, read the session id, send the
  # initialized notification. Returns the session id for subsequent calls.
  def open_session(headers: @headers)
    rpc("initialize", params: initialize_params, headers: headers)
    assert_response :success
    assert_equal "bilancio", JSON.parse(response.body).dig("result", "serverInfo", "name")
    session = response.headers["mcp-session-id"]
    assert session.present?, "initialize must issue an Mcp-Session-Id header"
    rpc("notifications/initialized", id: nil, headers: headers, session: session)
    session
  end

  def tool_text
    JSON.parse(response.body).dig("result", "content", 0, "text")
  end

  test "401 without a token, with an unknown token, with a revoked token" do
    rpc("initialize", params: initialize_params, headers: {})
    assert_response :unauthorized

    rpc("initialize", params: initialize_params, headers: { authorization: "Bearer nope" })
    assert_response :unauthorized

    @record.revoke!
    rpc("initialize", params: initialize_params)
    assert_response :unauthorized
  end

  test "401 when the token user is blocked" do
    @user.update!(blocked: true)
    rpc("initialize", params: initialize_params)
    assert_response :unauthorized
  end

  test "initialize and tools/list expose the three tools" do
    session = open_session

    rpc("tools/list", id: 2, session: session)
    assert_response :success
    names = JSON.parse(response.body).dig("result", "tools").map { |t| t["name"] }
    assert_equal %w[bilancio_add_operation bilancio_list_accounts bilancio_list_types], names.sort
  end

  test "bilancio_add_operation creates the operation with the token user" do
    session = open_session
    assert_difference("Operation.count") do
      rpc("tools/call", params: { name: "bilancio_add_operation",
                                  arguments: { amount: "12,50", type: @type.name, account: accounts(:one).name } },
                        id: 3, session: session)
    end
    assert_response :success
    op = Operation.order(:id).last
    assert_equal 12.5, op.amount.to_f
    assert_equal @user.id, op.user_id
    assert_equal @type.id, op.type_id
    assert_includes tool_text, "registrata"
  end

  test "bilancio_list_types and bilancio_list_accounts return JSON text" do
    session = open_session
    rpc("tools/call", params: { name: "bilancio_list_types", arguments: {} }, id: 4, session: session)
    assert_response :success
    assert_includes tool_text, @type.name

    rpc("tools/call", params: { name: "bilancio_list_accounts", arguments: {} }, id: 5, session: session)
    assert_response :success
    assert_includes tool_text, accounts(:one).name
  end

  test "403 when the token lacks the scope required by the tool" do
    _, reader = ApiToken.create_with_token!(@user, name: "reader", scopes: %w[types:read])
    h = { authorization: "Bearer #{reader}" }

    rpc("tools/call", params: { name: "bilancio_add_operation", arguments: { amount: 5, type: @type.name } }, headers: h)
    assert_response :forbidden

    rpc("tools/call", params: { name: "bilancio_list_accounts", arguments: {} }, headers: h)
    assert_response :forbidden

    session = open_session(headers: h)
    rpc("tools/call", params: { name: "bilancio_list_types", arguments: {} }, headers: h, session: session)
    assert_response :success
  end

  test "validation errors come back as tool error results with the API messages" do
    session = open_session
    rpc("tools/call", params: { name: "bilancio_add_operation", arguments: { amount: "abc", type: @type.name } }, session: session)
    assert_response :success
    result = JSON.parse(response.body)["result"]
    assert_equal true, result["isError"]
    assert_includes tool_text, "non valido"
  end

  test "429 when the shared rate limit is exceeded" do
    Api::V1::OperationsController.stub(:throttled?, true) do
      rpc("tools/call", params: { name: "bilancio_add_operation", arguments: { amount: 5, type: @type.name } })
      assert_response 429
    end
  end
end
