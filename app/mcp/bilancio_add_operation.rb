# MCP tool: registra una spesa o un'entrata. Riusa OperationInput, la stessa
# validazione dell'endpoint HTTP API, con gli stessi messaggi di errore.
class BilancioAddOperation < MCP::Tool
  tool_name "bilancio_add_operation"
  description "Registra una spesa (segno -) o un'entrata (segno +) in BilancioFamiliare. " \
              "amount accetta anche stringhe come '12,50' o '€ 12.50'; type è il nome o l'id della categoria; " \
              "account è il nome o l'id del conto (opzionale); user è nome, email o id (default: utente del token)."

  input_schema(
    properties: {
      amount: { type: %w[string number], description: "Importo, es. 12.5 oppure '12,50'" },
      type: { type: "string", description: "Nome o id della categoria (obbligatorio)" },
      sign: { type: "string", enum: %w[+ -], description: "'-' spesa (default), '+' entrata" },
      date: { type: "string", description: "Data ISO YYYY-MM-DD (default: oggi)" },
      account: { type: "string", description: "Nome o id del conto (opzionale)" },
      user: { type: "string", description: "Nome, email o id utente (default: utente del token)" },
      note: { type: "string", description: "Nota libera" }
    },
    required: %w[amount type]
  )

  class << self
    def call(server_context:, **args)
      user = User.find_by(id: server_context.auth_info&.subject)
      return error_response("utente del token non trovato") unless user

      input = OperationInput.new(args, current_user: user)
      return error_response(input.error.values.flatten.join("; ")) unless input.error.empty?

      operation = Operation.new(input.attributes)
      return error_response(operation.errors.full_messages.join("; ")) unless operation.save

      MCP::Tool::Response.new([{
                                type: "text",
                                text: "Operazione registrata: id #{operation.id}, #{operation.date} " \
              "#{operation.sign} #{operation.amount.to_f} #{operation.type.name}" \
              "#{operation.account ? " su #{operation.account.name}" : ''}"
                              }])
    end

    private

    def error_response(message)
      MCP::Tool::Response.new([{ type: "text", text: message }], error: true)
    end
  end
end
