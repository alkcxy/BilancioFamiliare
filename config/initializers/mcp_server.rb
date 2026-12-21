# Builds the MCP server and its Streamable HTTP transport, wrapped by
# BilancioMcpEndpoint (ApiToken auth + per-tool scopes). Rebuilt by to_prepare
# so dev reloading cannot leave a stale endpoint; stateful mode assumes single-process puma.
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
