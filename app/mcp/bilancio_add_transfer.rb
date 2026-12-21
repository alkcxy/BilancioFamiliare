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

      from = nil
      if args[:from_account].present?
        from = find_account(args[:from_account])
        return error_response("conto di origine non trovato: #{args[:from_account]}") if from.nil?
      end
      to = nil
      if args[:to_account].present?
        to = find_account(args[:to_account])
        return error_response("conto di destinazione non trovato: #{args[:to_account]}") if to.nil?
      end
      return error_response("serve almeno un conto: indica from_account o to_account") if from.nil? && to.nil?

      amount = parse_amount(args[:amount])
      return error_response("importo non valido: #{args[:amount].inspect}") if amount.nil? || amount <= 0 || amount > Transfer::MAX_TARGET

      date = parse_date(args[:date])
      return error_response("data non valida: #{args[:date].inspect}") if date.nil?

      transfer = Transfer.new(from_account: from, to_account: to, amount: amount,
                              date: date, user: user, note: args[:note])
      if transfer.save
        json_response(transfer_json(transfer))
      else
        error_response(transfer.errors.full_messages.join("; "))
      end
    end
  end
end
