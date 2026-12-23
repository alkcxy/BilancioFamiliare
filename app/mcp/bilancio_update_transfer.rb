# MCP tool: updates an existing transfer. Only the passed fields change;
# model validations apply (at least one account, different accounts, balance).
class BilancioUpdateTransfer < BilancioTool
  tool_name "bilancio_update_transfer"
  description "Modifica un trasferimento esistente di BilancioFamiliare (id obbligatorio) nei campi passati: amount, date, note, from_account, to_account."

  input_schema(
    properties: {
      id: { type: %w[integer string], description: "Id del trasferimento da modificare" },
      amount: { type: %w[string number], description: "Nuovo importo" },
      date: { type: "string", description: "Nuova data ISO YYYY-MM-DD" },
      note: { type: "string", description: "Nuova nota" },
      from_account: { type: "string", description: "Nome o id del conto di origine" },
      to_account: { type: "string", description: "Nome o id del conto di destinazione" }
    },
    required: %w[id]
  )

  class << self
    def call(**args)
      transfer = Movement.transfers.find_by(id: parse_integer(args[:id]))
      return error_response("trasferimento non trovato: #{args[:id]}") if transfer.nil?

      attrs = {}
      error = assign_amount(attrs, args, :amount, max: Movement::MAX_TARGET, positive: true) ||
              assign_date(attrs, args, :date) ||
              assign_account(attrs, args, :from_account, as: :from_account_id, error_label: "conto di origine non trovato") ||
              assign_account(attrs, args, :to_account, as: :to_account_id, error_label: "conto di destinazione non trovato")
      return error_response(error) if error

      attrs[:note] = args[:note] if args.key?(:note)

      update_response(transfer, attrs) { |t| transfer_json(t) }
    end
  end
end
