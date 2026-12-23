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
      op = Movement.operations.find_by(id: parse_integer(args[:id]))
      return error_response("operazione non trovata: #{args[:id]}") if op.nil?

      attrs = {}
      error = assign_amount(attrs, args, :amount, max: OperationInput::MAX_AMOUNT, positive: true) ||
              assign_date(attrs, args, :date) ||
              assign_type(attrs, args, :type) ||
              assign_user(attrs, args, :user)
      return error_response(error) if error

      # account and sign map onto the movement sides, like the HTTP facade
      if args.key?(:account) || args.key?(:sign)
        account = args.key?(:account) ? find_account(args[:account]) : op.account
        return error_response("conto non trovato: #{args[:account]}") if args.key?(:account) && account.nil?

        sign = args.key?(:sign) ? args[:sign] : op.sign
        return error_response("segno non valido: #{args[:sign].inspect}") if args.key?(:sign) && !%w[+ -].include?(sign)

        if account.nil?
          attrs[:from_account_id] = nil
          attrs[:to_account_id] = nil
          attrs[:sign] = sign
        elsif sign == "+"
          attrs[:from_account_id] = nil
          attrs[:to_account_id] = account.id
          attrs[:sign] = nil
        else
          attrs[:from_account_id] = account.id
          attrs[:to_account_id] = nil
          attrs[:sign] = nil
        end
      end
      attrs[:note] = args[:note] if args.key?(:note)

      update_response(op, attrs) { |o| operation_json(o) }
    end
  end
end
