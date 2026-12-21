# MCP tool: updates an existing account. Only the passed fields change.
class BilancioUpdateAccount < BilancioTool
  tool_name "bilancio_update_account"
  description "Modifica un conto esistente di BilancioFamiliare (id obbligatorio) nei campi passati: name, kind, iban, opening_balance, opening_date, allow_negative, description, user."

  input_schema(
    properties: {
      id: { type: %w[integer string], description: "Id del conto da modificare" },
      name: { type: "string", description: "Nuovo nome" },
      kind: { type: "string", enum: %w[bank cash investment], description: "Nuovo tipo" },
      iban: { type: "string", description: "Nuovo IBAN" },
      opening_balance: { type: %w[string number], description: "Nuovo saldo iniziale" },
      opening_date: { type: "string", description: "Nuova data di apertura ISO YYYY-MM-DD" },
      allow_negative: { type: %w[boolean string], description: "Consente saldo negativo" },
      description: { type: "string", description: "Nuova descrizione" },
      user: { type: "string", description: "Nome, email o id dell'utente proprietario" }
    },
    required: %w[id]
  )

  class << self
    def call(**args)
      account = Account.find_by(id: parse_integer(args[:id]))
      return error_response("conto non trovato: #{args[:id]}") if account.nil?

      attrs = {}
      attrs[:name] = args[:name] if args.key?(:name)
      attrs[:kind] = args[:kind] if args.key?(:kind)
      attrs[:iban] = args[:iban] if args.key?(:iban)
      attrs[:description] = args[:description] if args.key?(:description)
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
      if args.key?(:user)
        user = find_user(args[:user])
        return error_response("utente non trovato: #{args[:user]}") if user.nil?

        attrs[:user_id] = user.id
      end
      return error_response("nessun campo da aggiornare") if attrs.empty?

      if account.update(attrs)
        json_response(account_json(account.reload))
      else
        error_response(account.errors.full_messages.join("; "))
      end
    end
  end
end
