# MCP tool: updates an existing operation. Only the passed fields change;
# model validations apply (account open at the date, balance, enabled type).
class BilancioUpdateOperation < BilancioTool
  tool_name "bilancio_update_operation"
  description "Modifica un'operazione esistente di BilancioFamiliare (id obbligatorio) nei campi passati: amount, sign, date, type, account, note, user."

  input_schema(
    properties: {
      id: { type: %w[integer string], description: "Id dell'operazione da modificare" },
      amount: { type: %w[string number], description: "Nuovo importo, es. 12.5 oppure '12,50'" },
      sign: { type: "string", enum: %w[+ -], description: "'-' spesa, '+' entrata" },
      date: { type: "string", description: "Nuova data ISO YYYY-MM-DD" },
      type: { type: "string", description: "Nome o id della categoria" },
      account: { type: "string", description: "Nome o id del conto" },
      note: { type: "string", description: "Nuova nota" },
      user: { type: "string", description: "Nome, email o id utente" }
    },
    required: %w[id]
  )

  class << self
    def call(**args)
      op = Operation.find_by(id: parse_integer(args[:id]))
      return error_response("operazione non trovata: #{args[:id]}") if op.nil?

      attrs = {}
      if args.key?(:amount)
        amount = parse_amount(args[:amount])
        return error_response("importo non valido: #{args[:amount].inspect}") if amount.nil? || amount <= 0 || amount > OperationInput::MAX_AMOUNT

        attrs[:amount] = amount
      end
      if args.key?(:sign)
        return error_response("segno non valido: #{args[:sign].inspect}") unless %w[+ -].include?(args[:sign])

        attrs[:sign] = args[:sign]
      end
      if args.key?(:date)
        date = parse_date(args[:date])
        return error_response("data non valida: #{args[:date].inspect}") if date.nil?

        attrs[:date] = date
      end
      if args.key?(:type)
        type = find_type(args[:type])
        return error_response("categoria non trovata: #{args[:type]}") if type.nil?

        attrs[:type_id] = type.id
      end
      if args.key?(:account)
        account = find_account(args[:account])
        return error_response("conto non trovato: #{args[:account]}") if account.nil?

        attrs[:account_id] = account.id
      end
      if args.key?(:user)
        user = find_user(args[:user])
        return error_response("utente non trovato: #{args[:user]}") if user.nil?

        attrs[:user_id] = user.id
      end
      attrs[:note] = args[:note] if args.key?(:note)
      return error_response("nessun campo da aggiornare") if attrs.empty?

      if op.update(attrs)
        json_response(operation_json(op.reload))
      else
        error_response(op.errors.full_messages.join("; "))
      end
    end
  end
end
