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
      error = assign_amount(attrs, args, :opening_balance, error_label: "saldo iniziale non valido") ||
              assign_date(attrs, args, :opening_date, error_label: "data di apertura non valida") ||
              assign_bool(attrs, args, :allow_negative) ||
              assign_user(attrs, args, :user)
      return error_response(error) if error

      assign_raw(attrs, args, :name, :kind, :iban, :description)

      update_response(account, attrs) { |a| account_json(a) }
    end
  end
end
