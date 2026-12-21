# MCP tool: records a transfer between two accounts, or an adjustment when
# one side is omitted (money entering/leaving the tracked perimeter).
class BilancioAddTransfer < BilancioTool
  tool_name "bilancio_add_transfer"
  description "Registra un trasferimento tra conti di BilancioFamiliare. from_account e to_account accettano nome o id; omettendone uno si registra un aggiustamento (entrata/uscita dal perimetro). note obbligatoria."

  input_schema(
    properties: {
      from_account: { type: "string", description: "Nome o id del conto di origine (opzionale)" },
      to_account: { type: "string", description: "Nome o id del conto di destinazione (opzionale)" },
      amount: { type: %w[string number], description: "Importo, es. 100 oppure '100,50'" },
      date: { type: "string", description: "Data ISO YYYY-MM-DD (default: oggi)" },
      note: { type: "string", description: "Nota obbligatorio che spiega il movimento" },
      user: { type: "string", description: "Nome, email o id utente (default: utente del token)" }
    },
    required: %w[amount note]
  )

  class << self
    def call(server_context:, **args)
      user = args[:user].present? ? find_user(args[:user]) : current_user(server_context)
      return error_response("utente non trovato: #{args[:user]}") if user.nil?

      attrs = { user_id: user.id, note: args[:note] }
      error = assign_account(attrs, args, :from_account, as: :from_account_id, error_label: "conto di origine non trovato") ||
              assign_account(attrs, args, :to_account, as: :to_account_id, error_label: "conto di destinazione non trovato")
      return error_response(error) if error
      return error_response("serve almeno un conto: indica from_account o to_account") if attrs[:from_account_id].nil? && attrs[:to_account_id].nil?

      error = assign_amount(attrs, args, :amount, max: Transfer::MAX_TARGET, positive: true) ||
              assign_date(attrs, args, :date)
      return error_response(error) if error

      attrs[:date] ||= Date.current
      save_response(Transfer.new(attrs)) { |t| transfer_json(t) }
    end
  end
end
