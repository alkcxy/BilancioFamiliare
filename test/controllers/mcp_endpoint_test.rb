require "test_helper"

class McpEndpointTest < ActionDispatch::IntegrationTest
  ALL_TOOL_SCOPES = {
    "bilancio_add_operation" => "operations:create",
    "bilancio_list_operations" => "operations:read",
    "bilancio_update_operation" => "operations:update",
    "bilancio_add_transfer" => "transfers:create",
    "bilancio_list_transfers" => "transfers:read",
    "bilancio_update_transfer" => "transfers:update",
    "bilancio_list_accounts" => "accounts:read",
    "bilancio_create_account" => "accounts:create",
    "bilancio_update_account" => "accounts:update",
    "bilancio_list_types" => "types:read",
    "bilancio_create_type" => "types:create",
    "bilancio_update_type" => "types:update",
    "bilancio_list_users" => "users:read"
  }.freeze

  setup do
    host! "localhost" # the transport validates the Host header against loopback defaults
    @user = users(:one)
    @type = Type.create!(name: "SpesaMCP")
    @record, @token = ApiToken.create_with_token!(@user, name: "mcp", scopes: ApiToken::SCOPES)
    @headers = { authorization: "Bearer #{@token}" }
    # The rate limit counter is class-level state: reset it so tests stay order-independent.
    Api::V1::OperationsController.instance_variable_set(:@counters, {})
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

  test "initialize and tools/list expose all thirteen tools" do
    session = open_session

    rpc("tools/list", id: 2, session: session)
    assert_response :success
    names = JSON.parse(response.body).dig("result", "tools").map { |t| t["name"] }
    assert_equal ALL_TOOL_SCOPES.keys.sort, names.sort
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

  test "401 with an expired token" do
    record, token = ApiToken.create_with_token!(@user, name: "expiring", scopes: %w[operations:create], expires_at: 1.hour.from_now)
    record.update_column(:expires_at, 1.hour.ago)
    rpc("initialize", params: initialize_params, headers: { authorization: "Bearer #{token}" })
    assert_response :unauthorized
  end

  test "403 for a tool name without a mapped scope (default deny)" do
    rpc("tools/call", params: { name: "bilancio_unknown_tool", arguments: {} })
    assert_response :forbidden
  end

  test "malformed tools/call params and batch bodies never produce a 500" do
    post "/mcp", params: { jsonrpc: "2.0", method: "tools/call", params: "x", id: 1 }.to_json,
                 headers: @headers.merge("CONTENT_TYPE" => "application/json")
    assert_not_equal 500, response.status

    assert_no_difference("Operation.count") do
      post "/mcp", params: [{ jsonrpc: "2.0", method: "tools/call",
                              params: { name: "bilancio_add_operation", arguments: { amount: 5, type: @type.name } }, id: 1 }].to_json,
                   headers: @headers.merge("CONTENT_TYPE" => "application/json")
    end
    assert_not_equal 500, response.status
  end

  test "tool validation errors cover the OperationInput branches" do
    session = open_session

    rpc("tools/call", params: { name: "bilancio_add_operation", arguments: { amount: 5 } }, session: session)
    assert_equal true, JSON.parse(response.body).dig("result", "isError")
    # the gem rejects missing required schema arguments before the tool runs
    assert_includes tool_text, "Missing required arguments"

    disabled = Type.create!(name: "VecchiaMCP", disabled: true)
    rpc("tools/call", params: { name: "bilancio_add_operation", arguments: { amount: 5, type: disabled.name } }, session: session)
    assert_includes tool_text, "non trovata"

    rpc("tools/call", params: { name: "bilancio_add_operation", arguments: { amount: 5, type: @type.name, sign: "x" } }, session: session)
    # the input schema enum rejects an invalid sign before the tool runs
    assert_includes tool_text, "is not one of"

    rpc("tools/call", params: { name: "bilancio_add_operation", arguments: { amount: 5, type: @type.name, account: "ContoInesistente" } }, session: session)
    assert_includes tool_text, "non trovato"

    rpc("tools/call", params: { name: "bilancio_add_operation", arguments: { amount: 5, type: @type.name, date: "non-una-data" } }, session: session)
    assert_includes tool_text, "non valida"
  end

  test "MCP error messages match the HTTP API messages for the same input" do
    post "/api/v1/operations", params: { amount: "abc", type: @type.name }, headers: @headers, as: :json
    assert_response :unprocessable_content
    http_message = JSON.parse(response.body)["amount"].first

    session = open_session
    rpc("tools/call", params: { name: "bilancio_add_operation", arguments: { amount: "abc", type: @type.name } }, session: session)
    assert_equal true, JSON.parse(response.body).dig("result", "isError")
    assert_equal http_message, tool_text
  end

  test "403 for every tool when the token lacks its scope" do
    _, limited = ApiToken.create_with_token!(@user, name: "limited", scopes: %w[types:read])
    h = { authorization: "Bearer #{limited}" }
    ALL_TOOL_SCOPES.each do |tool, scope|
      next if scope == "types:read"

      rpc("tools/call", params: { name: tool, arguments: {} }, headers: h)
      assert_response :forbidden, "expected 403 for #{tool} without scope #{scope}"
    end
  end

  test "every tool passes the scope gate with a full-scope token" do
    session = open_session
    ALL_TOOL_SCOPES.each_key do |tool|
      rpc("tools/call", params: { name: tool, arguments: {} }, session: session)
      assert_response :success, "expected the scope gate to pass for #{tool}"
    end
  end

  test "bilancio_list_operations lists operations with filters" do
    session = open_session
    op = Operation.create!(sign: "-", amount: 42, type_id: @type.id, user_id: @user.id,
                           account_id: accounts(:one).id, date: Date.new(2026, 3, 10), note: "list test")
    rpc("tools/call", params: { name: "bilancio_list_operations",
                                arguments: { year: 2026, month: 3, account: accounts(:one).name } }, session: session)
    assert_response :success
    rows = JSON.parse(tool_text)
    assert(rows.any? { |r| r["id"] == op.id && r["note"] == "list test" })
  end

  test "bilancio_update_operation updates fields and rejects unknown ids" do
    session = open_session
    op = Operation.create!(sign: "-", amount: 10, type_id: @type.id, user_id: @user.id,
                           account_id: accounts(:one).id, date: Date.new(2026, 3, 10), note: "prima")
    rpc("tools/call", params: { name: "bilancio_update_operation",
                                arguments: { id: op.id, amount: "20,50", note: "dopo" } }, session: session)
    assert_response :success
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    assert_equal 20.5, op.reload.amount.to_f
    assert_equal "dopo", op.note

    rpc("tools/call", params: { name: "bilancio_update_operation",
                                arguments: { id: 999_999, note: "x" } }, session: session)
    assert_equal true, JSON.parse(response.body).dig("result", "isError")
    assert_includes tool_text, "non trovata"
  end

  test "bilancio_add_transfer creates transfers, adjustments and validates input" do
    session = open_session
    assert_difference("Transfer.count") do
      rpc("tools/call", params: { name: "bilancio_add_transfer",
                                  arguments: { from_account: accounts(:one).name, to_account: accounts(:cash).name,
                                               amount: 25, note: "mcp transfer" } }, session: session)
    end
    assert_response :success
    t = Transfer.order(:id).last
    assert_equal 25.0, t.amount.to_f
    assert_equal accounts(:one).id, t.from_account_id

    rpc("tools/call", params: { name: "bilancio_add_transfer",
                                arguments: { to_account: accounts(:cash).name, amount: 5, note: "adj" } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")

    rpc("tools/call", params: { name: "bilancio_add_transfer",
                                arguments: { amount: 5, note: "nessun conto" } }, session: session)
    assert_equal true, JSON.parse(response.body).dig("result", "isError")
    assert_includes tool_text, "almeno un conto"
  end

  test "bilancio_list_transfers and bilancio_update_transfer" do
    session = open_session
    t = Transfer.create!(from_account: accounts(:one), to_account: accounts(:cash), amount: 30,
                         date: Date.new(2026, 3, 5), user: @user, note: "t list")
    rpc("tools/call", params: { name: "bilancio_list_transfers",
                                arguments: { year: 2026, account: accounts(:cash).name } }, session: session)
    assert_response :success
    assert(JSON.parse(tool_text).any? { |r| r["id"] == t.id })

    rpc("tools/call", params: { name: "bilancio_update_transfer",
                                arguments: { id: t.id, amount: 45, note: "aggiornato" } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    assert_equal 45.0, t.reload.amount.to_f
    assert_equal "aggiornato", t.note
  end

  test "bilancio_create_account and bilancio_update_account" do
    session = open_session
    rpc("tools/call", params: { name: "bilancio_create_account",
                                arguments: { name: "Conto MCP", kind: "bank", opening_balance: 100,
                                             opening_date: "2026-01-01" } }, session: session)
    assert_response :success
    account = Account.find_by(name: "Conto MCP")
    assert_not_nil account
    assert_equal 100.0, account.opening_balance.to_f

    rpc("tools/call", params: { name: "bilancio_update_account",
                                arguments: { id: account.id, name: "Conto MCP 2", allow_negative: true } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    assert_equal "Conto MCP 2", account.reload.name
    assert_equal true, account.allow_negative

    rpc("tools/call", params: { name: "bilancio_create_account",
                                arguments: { name: "Conto MCP 2" } }, session: session)
    assert_equal true, JSON.parse(response.body).dig("result", "isError")
  end

  test "bilancio_create_type and bilancio_update_type" do
    session = open_session
    rpc("tools/call", params: { name: "bilancio_create_type",
                                arguments: { name: "Categoria MCP", income: true } }, session: session)
    assert_response :success
    type = Type.find_by(name: "Categoria MCP")
    assert_not_nil type
    assert_equal true, type.income

    rpc("tools/call", params: { name: "bilancio_update_type",
                                arguments: { name: "Categoria MCP", new_name: "Categoria MCP 2", disabled: true } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    assert_equal "Categoria MCP 2", type.reload.name
    assert_equal true, type.disabled

    rpc("tools/call", params: { name: "bilancio_update_type",
                                arguments: { name: "Non Esiste", new_name: "x" } }, session: session)
    assert_equal true, JSON.parse(response.body).dig("result", "isError")
  end

  test "bilancio_list_users returns the users" do
    session = open_session
    rpc("tools/call", params: { name: "bilancio_list_users", arguments: {} }, session: session)
    assert_response :success
    assert(JSON.parse(tool_text).any? { |u| u["id"] == @user.id })
  end
end
