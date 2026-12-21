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
      transfer = Transfer.find_by(id: parse_integer(args[:id]))
      return error_response("trasferimento non trovato: #{args[:id]}") if transfer.nil?

      attrs = {}
      if args.key?(:amount)
        amount = parse_amount(args[:amount])
        return error_response("importo non valido: #{args[:amount].inspect}") if amount.nil? || amount <= 0 || amount > Transfer::MAX_TARGET

        attrs[:amount] = amount
      end
      if args.key?(:date)
        date = parse_date(args[:date])
        return error_response("data non valida: #{args[:date].inspect}") if date.nil?

        attrs[:date] = date
      end
      attrs[:note] = args[:note] if args.key?(:note)
      if args.key?(:from_account)
        from = find_account(args[:from_account])
        return error_response("conto di origine non trovato: #{args[:from_account]}") if from.nil?

        attrs[:from_account_id] = from.id
      end
      if args.key?(:to_account)
        to = find_account(args[:to_account])
        return error_response("conto di destinazione non trovato: #{args[:to_account]}") if to.nil?

        attrs[:to_account_id] = to.id
      end
      return error_response("nessun campo da aggiornare") if attrs.empty?

      if transfer.update(attrs)
        json_response(transfer_json(transfer.reload))
      else
        error_response(transfer.errors.full_messages.join("; "))
      end
    end
  end
end
