# Builds the MCP server (tools) and its Streamable HTTP transport, wrapped by
# BilancioMcpEndpoint which handles ApiToken auth and per-tool scopes.
# The endpoint is stored on config.x (not reloaded) and rebuilt by to_prepare,
# so dev code reloading cannot leave a stale or nil endpoint behind.
# Stateful mode: puma runs single-process in this deployment, so in-memory
# sessions are safe. If puma is ever scaled to multiple workers, switch to
# stateless: true (clients must then support the modern 2026-07-28 lifecycle)
# or introduce a shared session store.
Rails.application.config.to_prepare do
  server = MCP::Server.new(
    name: "bilancio",
    version: "1.0.0",
    tools: [BilancioAddOperation, BilancioListOperations, BilancioUpdateOperation,
            BilancioAddTransfer, BilancioListTransfers, BilancioUpdateTransfer,
            BilancioListAccounts, BilancioCreateAccount, BilancioUpdateAccount,
            BilancioListTypes, BilancioCreateType, BilancioUpdateType,
            BilancioListUsers]
  )
  transport = MCP::Server::Transports::StreamableHTTPTransport.new(
    server,
    enable_json_response: true,
    allowed_origins: :any,
    allowed_hosts: ENV.fetch("MCP_ALLOWED_HOSTS", "").split(",").map(&:strip).reject(&:empty?)
  )
  Rails.application.config.x.mcp_endpoint = BilancioMcpEndpoint.new(transport)
end
