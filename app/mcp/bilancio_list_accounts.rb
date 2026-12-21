# MCP tool: lists the accounts (id, name, kind, IBAN) as JSON.
class BilancioListAccounts < BilancioTool
  tool_name "bilancio_list_accounts"
  description "Elenca i conti di BilancioFamiliare con id, nome, tipo (bank/cash/investment), IBAN, saldo e data di apertura, in JSON."

  class << self
    def call(**_args)
      json_response(Account.order(:name).map { |a| account_json(a) })
    end
  end
end
