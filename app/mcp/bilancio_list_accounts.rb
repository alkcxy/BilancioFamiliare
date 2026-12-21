# MCP tool: elenca i conti (id, nome, tipo, IBAN) in formato JSON.
class BilancioListAccounts < MCP::Tool
  tool_name "bilancio_list_accounts"
  description "Elenca i conti di BilancioFamiliare con id, nome, tipo (bank/cash/investment) e IBAN, in JSON."

  class << self
    def call
      accounts = Account.order(:name).map { |a| { id: a.id, name: a.name, kind: a.kind, iban: a.iban } }
      MCP::Tool::Response.new([{ type: "text", text: JSON.generate(accounts) }])
    end
  end
end
