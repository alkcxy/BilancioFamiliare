# MCP tool: creates an account.
class BilancioCreateAccount < BilancioTool
  tool_name "bilancio_create_account"
  description "Crea un conto in BilancioFamiliare. kind deve essere bank, cash o investment; opening_date default oggi."

  input_schema(
    properties: {
      name: { type: "string", description: "Nome del conto (obbligatorio)" },
      kind: { type: "string", enum: %w[bank cash investment], description: "Tipo di conto (default bank)" },
      opening_balance: { type: %w[string number], description: "Saldo iniziale (default 0)" },
      opening_date: { type: "string", description: "Data di apertura ISO YYYY-MM-DD (default oggi)" },
      iban: { type: "string", description: "IBAN (opzionale)" },
      allow_negative: { type: %w[boolean string], description: "Consente saldo negativo (default false)" },
      description: { type: "string", description: "Descrizione (opzionale)" },
      user: { type: "string", description: "Nome, email o id dell'utente proprietario (opzionale)" }
    },
    required: %w[name]
  )

  class << self
    def call(**args)
      attrs = { name: args[:name], kind: args[:kind].presence || "bank" }
      if args.key?(:opening_balance)
        balance = parse_amount(args[:opening_balance])
        return error_response("saldo iniziale non valido: #{args[:opening_balance].inspect}") if balance.nil?

        attrs[:opening_balance] = balance
      end
      if args.key?(:opening_date)
        date = parse_date(args[:opening_date])
        return error_response("data di apertura non valida: #{args[:opening_date].inspect}") if date.nil?

        attrs[:opening_date] = date
      end
      if args.key?(:allow_negative)
        flag = parse_bool(args[:allow_negative])
        return error_response("allow_negative non valido: #{args[:allow_negative].inspect}") if flag.nil?

        attrs[:allow_negative] = flag
      end
      attrs[:iban] = args[:iban] if args.key?(:iban)
      attrs[:description] = args[:description] if args.key?(:description)
      if args[:user].present?
        user = find_user(args[:user])
        return error_response("utente non trovato: #{args[:user]}") if user.nil?

        attrs[:user_id] = user.id
      end

      account = Account.new(attrs)
      if account.save
        json_response(account_json(account))
      else
        error_response(account.errors.full_messages.join("; "))
      end
    end
  end
end
