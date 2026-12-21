# Rack app mounted at /mcp in front of the MCP Streamable HTTP transport.
# Authenticates the Bearer ApiToken (same digest lookup as the rest of the
# app), enforces the per-tool scope on tools/call, applies the shared rate
# limit to the write tool, then hands the request to the transport with
# env["mcp.auth_info"] set so tools read server_context.auth_info.
# No header or body is ever logged here.
class BilancioMcpEndpoint
  # Default deny: every tool must be mapped here to a token scope, mirroring
  # API_TOKEN_ACTION_SCOPES. Destroy actions are never exposed as tools.
  TOOL_SCOPES = {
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

  def initialize(transport)
    @transport = transport
  end

  def call(env)
    request = Rack::Request.new(env)
    token = request.get_header("HTTP_AUTHORIZATION").to_s.split(" ").last
    api_token = token.present? ? ApiToken.authenticate_by_token(token) : nil
    return json_error(401, "Not Authorized") if api_token.nil? || api_token.user.blocked?

    api_token.touch_last_used!
    user = api_token.user

    body = request.body.read
    request.body.rewind
    tool = mcp_tool_name(body)
    if tool
      scope = TOOL_SCOPES[tool]
      # Default deny: a tool without a mapped scope is forbidden for every token.
      return json_error(403, "Token missing required scope") if scope.nil?
      return json_error(403, "Token missing required scope '#{scope}'") unless api_token.allows?(scope)

      return json_error(429, "Too many requests: max 60 per minute per user") if tool == "bilancio_add_operation" && Api::V1::OperationsController.throttled?(user.id)
    end

    env["mcp.auth_info"] = MCP::Server::OAuth::AccessToken.new(
      token: token,
      scopes: api_token.scopes,
      subject: user.id.to_s,
      expires_at: api_token.expires_at&.to_i
    )
    @transport.call(env)
  end

  private

  def mcp_tool_name(body)
    parsed = JSON.parse(body)
    return nil unless parsed.is_a?(Hash) && parsed["method"] == "tools/call"

    params = parsed["params"]
    return nil unless params.is_a?(Hash)

    name = params["name"]
    name.is_a?(String) ? name : nil
  rescue JSON::ParserError
    nil
  end

  def json_error(status, message)
    [status, { "content-type" => "application/json" }, [JSON.generate({ error: message })]]
  end
end
