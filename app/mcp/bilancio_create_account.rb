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
      error = assign_amount(attrs, args, :opening_balance, error_label: "saldo iniziale non valido") ||
              assign_date(attrs, args, :opening_date, error_label: "data di apertura non valida") ||
              assign_bool(attrs, args, :allow_negative) ||
              assign_user(attrs, args, :user)
      return error_response(error) if error

      assign_raw(attrs, args, :iban, :description)

      save_response(Account.new(attrs)) { |a| account_json(a) }
    end
  end
end
