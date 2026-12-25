require "test_helper"

class McpEndpointTest < ActionDispatch::IntegrationTest
  TOOL_SCOPES = BilancioMcpEndpoint::TOOL_SCOPES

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
    assert_equal TOOL_SCOPES.keys.sort, names.sort
  end

  test "bilancio_add_operation creates the operation with the token user" do
    session = open_session
    assert_difference("Movement.count") do
      rpc("tools/call", params: { name: "bilancio_add_operation",
                                  arguments: { amount: "12,50", type: @type.name, account: accounts(:one).name } },
                        id: 3, session: session)
    end
    assert_response :success
    op = Movement.order(:id).last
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

  test "a token with only types:read can call bilancio_list_types" do
    _, reader = ApiToken.create_with_token!(@user, name: "reader", scopes: %w[types:read])
    h = { authorization: "Bearer #{reader}" }

    session = open_session(headers: h)
    rpc("tools/call", params: { name: "bilancio_list_types", arguments: {} }, headers: h, session: session)
    assert_response :success
  end

  test "429 when the shared rate limit counter is really exceeded" do
    # 60 hits on the same counter the HTTP API uses, then the MCP write tool
    # must be throttled too, with no side effect on the data.
    60.times { Api::V1::OperationsController.throttled?(@user.id) }
    assert_no_difference("Movement.count") do
      rpc("tools/call", params: { name: "bilancio_add_operation", arguments: { amount: 5, type: @type.name } })
      assert_response 429
    end
  end

  test "401 on tools/call when the token is revoked after the session opened" do
    session = open_session
    @record.revoke!
    rpc("tools/call", params: { name: "bilancio_list_accounts", arguments: {} }, session: session)
    assert_response :unauthorized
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

  test "malformed tools/call params and batch bodies are rejected with a JSON-RPC error" do
    post "/mcp", params: { jsonrpc: "2.0", method: "tools/call", params: "x", id: 1 }.to_json,
                 headers: @headers.merge("CONTENT_TYPE" => "application/json")
    assert_response :bad_request
    assert_equal(-32_600, JSON.parse(response.body).dig("error", "code"))

    assert_no_difference("Movement.count") do
      post "/mcp", params: [{ jsonrpc: "2.0", method: "tools/call",
                              params: { name: "bilancio_add_operation", arguments: { amount: 5, type: @type.name } }, id: 1 }].to_json,
                   headers: @headers.merge("CONTENT_TYPE" => "application/json")
    end
    assert_response :bad_request
    assert_equal(-32_600, JSON.parse(response.body).dig("error", "code"))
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
    TOOL_SCOPES.each do |tool, scope|
      next if scope == "types:read"

      rpc("tools/call", params: { name: tool, arguments: {} }, headers: h)
      assert_response :forbidden, "expected 403 for #{tool} without scope #{scope}"
    end
  end

  test "every tool passes the scope gate with a full-scope token" do
    session = open_session
    TOOL_SCOPES.each_key do |tool|
      rpc("tools/call", params: { name: tool, arguments: {} }, session: session)
      assert_response :success, "expected the scope gate to pass for #{tool}"
    end
  end

  test "bilancio_list_operations lists operations with filters" do
    session = open_session
    op = Movement.create!(from_account: accounts(:one), to_account: nil, amount: 42, type_id: @type.id, user_id: @user.id,
                          date: Date.new(2026, 3, 10), note: "list test")
    rpc("tools/call", params: { name: "bilancio_list_operations",
                                arguments: { year: 2026, month: 3, account: accounts(:one).name } }, session: session)
    assert_response :success
    rows = JSON.parse(tool_text)
    assert(rows.any? { |r| r["id"] == op.id && r["note"] == "list test" })
  end

  test "bilancio_update_operation updates fields and rejects unknown ids" do
    session = open_session
    op = Movement.create!(from_account: accounts(:one), to_account: nil, amount: 10, type_id: @type.id, user_id: @user.id,
                          date: Date.new(2026, 3, 10), note: "prima")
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

  test "bilancio_update_operation maps account and sign onto the movement sides" do
    session = open_session
    op = Movement.create!(from_account: accounts(:one), to_account: nil, amount: 10, type_id: @type.id, user_id: @user.id,
                          date: Date.new(2026, 3, 10), note: "prima")
    # flip direction on the same account: debit becomes credit
    rpc("tools/call", params: { name: "bilancio_update_operation",
                                arguments: { id: op.id, sign: "+" } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    op.reload
    assert_equal "+", op.sign
    assert_nil op.from_account_id
    assert_equal accounts(:one).id, op.to_account_id

    # move the movement to another account keeping the direction
    rpc("tools/call", params: { name: "bilancio_update_operation",
                                arguments: { id: op.id, account: accounts(:two).name } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    op.reload
    assert_equal "+", op.sign
    assert_equal accounts(:two).id, op.to_account_id
  end

  test "bilancio_list_operations filters by sign direction" do
    session = open_session
    debit = Movement.create!(from_account: accounts(:one), to_account: nil, amount: 42, type_id: @type.id, user_id: @user.id,
                             date: Date.new(2026, 3, 10), note: "uscita")
    credit = Movement.create!(from_account: nil, to_account: accounts(:one), amount: 77, type_id: @type.id, user_id: @user.id,
                              date: Date.new(2026, 3, 11), note: "entrata")
    rpc("tools/call", params: { name: "bilancio_list_operations",
                                arguments: { year: 2026, month: 3, sign: "-" } }, session: session)
    rows = JSON.parse(tool_text)
    assert(rows.any? { |r| r["id"] == debit.id })
    assert_not(rows.any? { |r| r["id"] == credit.id })

    rpc("tools/call", params: { name: "bilancio_list_operations",
                                arguments: { year: 2026, month: 3, sign: "+" } }, session: session)
    rows = JSON.parse(tool_text)
    assert(rows.any? { |r| r["id"] == credit.id })
    assert_not(rows.any? { |r| r["id"] == debit.id })
  end

  test "bilancio_add_transfer creates transfers, adjustments and validates input" do
    session = open_session
    assert_difference("Movement.count") do
      rpc("tools/call", params: { name: "bilancio_add_transfer",
                                  arguments: { from_account: accounts(:one).name, to_account: accounts(:cash).name,
                                               amount: 25, note: "mcp transfer" } }, session: session)
    end
    assert_response :success
    t = Movement.order(:id).last
    assert_equal 25.0, t.amount.to_f
    assert_equal accounts(:one).id, t.from_account_id

    assert_difference("Movement.count") do
      rpc("tools/call", params: { name: "bilancio_add_transfer",
                                  arguments: { to_account: accounts(:cash).name, amount: 5, note: "adj" } }, session: session)
    end
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    adjustment = Movement.order(:id).last
    assert_nil adjustment.from_account_id
    assert_equal accounts(:cash).id, adjustment.to_account_id

    rpc("tools/call", params: { name: "bilancio_add_transfer",
                                arguments: { amount: 5, note: "nessun conto" } }, session: session)
    assert_equal true, JSON.parse(response.body).dig("result", "isError")
    assert_includes tool_text, "almeno un conto"
  end

  test "bilancio_list_transfers and bilancio_update_transfer" do
    session = open_session
    t = Movement.create!(from_account: accounts(:one), to_account: accounts(:cash), amount: 30,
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

  test "each scope unlocks exactly its own tools" do
    TOOL_SCOPES.group_by { |_, scope| scope }.each do |scope, tools|
      _, token = ApiToken.create_with_token!(@user, name: "scope-#{scope}", scopes: [scope])
      h = { authorization: "Bearer #{token}" }
      session = open_session(headers: h)

      tools.map(&:first).each do |tool|
        rpc("tools/call", params: { name: tool, arguments: {} }, headers: h, session: session)
        assert_response :success, "expected #{tool} to pass the gate with scope #{scope}"
      end

      other = TOOL_SCOPES.keys.find { |t| TOOL_SCOPES[t] != scope }
      rpc("tools/call", params: { name: other, arguments: {} }, headers: h, session: session)
      assert_response :forbidden, "expected #{other} to be forbidden with scope #{scope}"
    end
  end

  test "the user argument attributes records to another user and rejects unknown or blocked users" do
    session = open_session
    other = users(:two)

    rpc("tools/call", params: { name: "bilancio_add_operation",
                                arguments: { amount: 5, type: @type.name, account: accounts(:one).name,
                                             user: other.name } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    op = Movement.order(:id).last
    assert_equal other.id, op.user_id

    rpc("tools/call", params: { name: "bilancio_update_operation",
                                arguments: { id: op.id, user: @user.name } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    assert_equal @user.id, op.reload.user_id

    rpc("tools/call", params: { name: "bilancio_add_operation",
                                arguments: { amount: 5, type: @type.name, account: accounts(:one).name,
                                             user: "Sconosciuto" } }, session: session)
    assert_equal true, JSON.parse(response.body).dig("result", "isError")
    assert_includes tool_text, "non trovato"

    blocked = User.create!(name: "Blocked MCP", email: "blocked@mcp.example", password: "password123", blocked: true)
    rpc("tools/call", params: { name: "bilancio_add_operation",
                                arguments: { amount: 5, type: @type.name, account: accounts(:one).name,
                                             user: blocked.name } }, session: session)
    assert_equal true, JSON.parse(response.body).dig("result", "isError")
    assert_includes tool_text, "non trovato"

    rpc("tools/call", params: { name: "bilancio_add_transfer",
                                arguments: { to_account: accounts(:cash).name, amount: 5, note: "cross",
                                             user: other.email } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    assert_equal other.id, Movement.order(:id).last.user_id

    rpc("tools/call", params: { name: "bilancio_create_account",
                                arguments: { name: "Conto Cross", user: other.name } }, session: session)
    account = Account.find_by(name: "Conto Cross")
    assert_not_nil account
    assert_equal other.id, account.user_id

    rpc("tools/call", params: { name: "bilancio_update_account",
                                arguments: { id: account.id, user: @user.name } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
    assert_equal @user.id, account.reload.user_id
  end

  test "bilancio_list_operations rejects invalid filters" do
    session = open_session
    { { year: "abc" } => "anno non valido",
      { year: 2026, month: 13 } => "mese non valido",
      { limit: 0 } => "limite non valido",
      { limit: "x" } => "limite non valido",
      { account: "ContoInesistente" } => "conto non trovato",
      { type: "CategoriaInesistente" } => "categoria non trovata" }.each do |arguments, message|
      rpc("tools/call", params: { name: "bilancio_list_operations", arguments: arguments }, session: session)
      assert_equal true, JSON.parse(response.body).dig("result", "isError"), "expected an error for #{arguments}"
      assert_includes tool_text, message
    end

    # month without year is ignored, not an error
    rpc("tools/call", params: { name: "bilancio_list_operations", arguments: { month: 3 } }, session: session)
    assert_equal false, JSON.parse(response.body).dig("result", "isError")
  end

  test "bilancio_list_transfers rejects invalid filters" do
    session = open_session
    { { year: "abc" } => "anno non valido",
      { year: 2026, month: 0 } => "mese non valido",
      { account: "ContoInesistente" } => "conto non trovato",
      { limit: -1 } => "limite non valido" }.each do |arguments, message|
      rpc("tools/call", params: { name: "bilancio_list_transfers", arguments: arguments }, session: session)
      assert_equal true, JSON.parse(response.body).dig("result", "isError"), "expected an error for #{arguments}"
      assert_includes tool_text, message
    end
  end

  test "bilancio_update_operation rejects invalid fields without touching the record" do
    session = open_session
    op = Movement.create!(from_account: accounts(:one), to_account: nil, amount: 10, type_id: @type.id, user_id: @user.id,
                          date: Date.new(2026, 3, 10), note: "prima")
    { { id: op.id, amount: "abc" } => "importo non valido",
      { id: op.id, amount: 0 } => "importo non valido",
      { id: op.id, date: "non-una-data" } => "data non valida",
      { id: op.id, type: "CategoriaInesistente" } => "categoria non trovata",
      { id: op.id, account: "ContoInesistente" } => "conto non trovato",
      { id: op.id, user: "Sconosciuto" } => "utente non trovato",
      { id: op.id } => "nessun campo da aggiornare" }.each do |arguments, message|
      rpc("tools/call", params: { name: "bilancio_update_operation", arguments: arguments }, session: session)
      assert_equal true, JSON.parse(response.body).dig("result", "isError"), "expected an error for #{arguments}"
      assert_includes tool_text, message
    end
    assert_equal 10.0, op.reload.amount.to_f
    assert_equal "prima", op.note
  end

  test "bilancio_update_transfer rejects invalid fields" do
    session = open_session
    t = Movement.create!(from_account: accounts(:one), to_account: accounts(:cash), amount: 30,
                         date: Date.new(2026, 3, 5), user: @user, note: "t")
    { { id: 999_999, amount: 5 } => "trasferimento non trovato",
      { id: t.id, amount: "abc" } => "importo non valido",
      { id: t.id, date: "non-una-data" } => "data non valida",
      { id: t.id, from_account: "ContoInesistente" } => "conto di origine non trovato",
      { id: t.id, to_account: "ContoInesistente" } => "conto di destinazione non trovato",
      { id: t.id } => "nessun campo da aggiornare" }.each do |arguments, message|
      rpc("tools/call", params: { name: "bilancio_update_transfer", arguments: arguments }, session: session)
      assert_equal true, JSON.parse(response.body).dig("result", "isError"), "expected an error for #{arguments}"
      assert_includes tool_text, message
    end
    assert_equal 30.0, t.reload.amount.to_f
  end

  test "bilancio_add_transfer rejects invalid input" do
    session = open_session
    cash = accounts(:cash).name
    { { to_account: cash, amount: 5, note: "x", user: "Sconosciuto" } => "utente non trovato",
      { from_account: "ContoInesistente", amount: 5, note: "x" } => "conto di origine non trovato",
      { to_account: "ContoInesistente", amount: 5, note: "x" } => "conto di destinazione non trovato",
      { to_account: cash, amount: "abc", note: "x" } => "importo non valido",
      { to_account: cash, amount: 0, note: "x" } => "importo non valido",
      { to_account: cash, amount: Movement::MAX_TARGET + 1, note: "x" } => "importo non valido",
      { to_account: cash, amount: 5, note: "x", date: "non-una-data" } => "data non valida" }.each do |arguments, message|
      rpc("tools/call", params: { name: "bilancio_add_transfer", arguments: arguments }, session: session)
      assert_equal true, JSON.parse(response.body).dig("result", "isError"), "expected an error for #{arguments}"
      assert_includes tool_text, message
    end
  end

  test "bilancio_create_account and bilancio_update_account reject invalid input" do
    session = open_session
    { { name: "Conto Bad", opening_balance: "abc" } => "saldo iniziale non valido",
      { name: "Conto Bad", opening_date: "non-una-data" } => "data di apertura non valida",
      { name: "Conto Bad", allow_negative: "forse" } => "allow_negative non valido",
      { name: "Conto Bad", user: "Sconosciuto" } => "utente non trovato" }.each do |arguments, message|
      rpc("tools/call", params: { name: "bilancio_create_account", arguments: arguments }, session: session)
      assert_equal true, JSON.parse(response.body).dig("result", "isError"), "expected an error for #{arguments}"
      assert_includes tool_text, message
    end
    assert_nil Account.find_by(name: "Conto Bad")

    account = Account.create!(name: "Conto Valid", kind: "bank", opening_date: Date.new(2026, 1, 1), user: @user)
    { { id: 999_999, name: "x" } => "conto non trovato",
      { id: account.id, opening_balance: "abc" } => "saldo iniziale non valido",
      { id: account.id, allow_negative: "forse" } => "allow_negative non valido",
      { id: account.id, user: "Sconosciuto" } => "utente non trovato",
      { id: account.id } => "nessun campo da aggiornare" }.each do |arguments, message|
      rpc("tools/call", params: { name: "bilancio_update_account", arguments: arguments }, session: session)
      assert_equal true, JSON.parse(response.body).dig("result", "isError"), "expected an error for #{arguments}"
      assert_includes tool_text, message
    end
  end

  test "bilancio_create_type and bilancio_update_type reject invalid input" do
    session = open_session
    { { name: "Cat Bad", income: "forse" } => "income non valido",
      { name: "Cat Bad", master_type: "CategoriaInesistente" } => "categoria padre non trovata",
      { name: "Cat Bad", spending_roof: "abc" } => "tetto di spesa non valido" }.each do |arguments, message|
      rpc("tools/call", params: { name: "bilancio_create_type", arguments: arguments }, session: session)
      assert_equal true, JSON.parse(response.body).dig("result", "isError"), "expected an error for #{arguments}"
      assert_includes tool_text, message
    end
    assert_nil Type.find_by(name: "Cat Bad")

    type = Type.create!(name: "Cat Valid")
    { { name: "CatInesistente", new_name: "x" } => "categoria non trovata",
      { name: type.name, income: "forse" } => "income non valido",
      { name: type.name, master_type: "CategoriaInesistente" } => "categoria padre non trovata",
      { name: type.name, spending_roof: "abc" } => "tetto di spesa non valido",
      { name: type.name } => "nessun campo da aggiornare" }.each do |arguments, message|
      rpc("tools/call", params: { name: "bilancio_update_type", arguments: arguments }, session: session)
      assert_equal true, JSON.parse(response.body).dig("result", "isError"), "expected an error for #{arguments}"
      assert_includes tool_text, message
    end
  end

  test "bilancio_list_operations filters orphan movements by their stored sign" do
    session = open_session
    orphan_debit = Movement.create!(from_account: nil, to_account: nil, sign: "-", amount: 15, type_id: @type.id, user_id: @user.id,
                                    date: Date.new(2026, 3, 12), note: "orfana uscita")
    orphan_credit = Movement.create!(from_account: nil, to_account: nil, sign: "+", amount: 25, type_id: @type.id, user_id: @user.id,
                                     date: Date.new(2026, 3, 13), note: "orfana entrata")

    rpc("tools/call", params: { name: "bilancio_list_operations",
                                arguments: { year: 2026, month: 3, sign: "-" } }, session: session)
    rows = JSON.parse(tool_text)
    assert(rows.any? { |r| r["id"] == orphan_debit.id })
    assert_not(rows.any? { |r| r["id"] == orphan_credit.id })

    rpc("tools/call", params: { name: "bilancio_list_operations",
                                arguments: { year: 2026, month: 3, sign: "+" } }, session: session)
    rows = JSON.parse(tool_text)
    assert(rows.any? { |r| r["id"] == orphan_credit.id })
    assert_not(rows.any? { |r| r["id"] == orphan_debit.id })
  end
end
