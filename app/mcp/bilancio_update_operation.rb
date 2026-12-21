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
      error = assign_amount(attrs, args, :amount, max: OperationInput::MAX_AMOUNT, positive: true) ||
              assign_date(attrs, args, :date) ||
              assign_type(attrs, args, :type) ||
              assign_account(attrs, args, :account, as: :account_id, error_label: "conto non trovato") ||
              assign_user(attrs, args, :user)
      return error_response(error) if error

      if args.key?(:sign)
        return error_response("segno non valido: #{args[:sign].inspect}") unless %w[+ -].include?(args[:sign])

        attrs[:sign] = args[:sign]
      end
      attrs[:note] = args[:note] if args.key?(:note)

      update_response(op, attrs) { |o| operation_json(o) }
    end
  end
end
