# MCP tool: lists operations with optional filters, as JSON.
class BilancioListOperations < BilancioTool
  tool_name "bilancio_list_operations"
  description "Elenca le operazioni (spese e entrate) di BilancioFamiliare con filtri opzionali per anno, mese, conto, categoria e segno, in JSON."

  input_schema(
    properties: {
      year: { type: %w[integer string], description: "Anno, es. 2026" },
      month: { type: %w[integer string], description: "Mese 1-12 (si usa con year)" },
      account: { type: "string", description: "Nome o id del conto" },
      type: { type: "string", description: "Nome o id della categoria" },
      sign: { type: "string", enum: %w[+ -], description: "'-' spese, '+' entrate" },
      limit: { type: %w[integer string], description: "Massimo risultati (default 50, max 200)" }
    }
  )

  class << self
    def call(**args)
      scope, error = filter_year_month(Movement.operations.includes(:type, :from_account, :to_account, :user), args)
      return error_response(error) if error

      if args[:account].present?
        account = find_account(args[:account])
        return error_response("conto non trovato: #{args[:account]}") if account.nil?

        scope = scope.where("from_account_id = :id OR to_account_id = :id", id: account.id)
      end
      if args[:type].present?
        type = find_type(args[:type], enabled_only: false)
        return error_response("categoria non trovata: #{args[:type]}") if type.nil?

        scope = scope.where(type_id: type.id)
      end
      scope = scope.with_sign(args[:sign]) if args[:sign].present?
      limit, error = parse_limit(args[:limit])
      return error_response(error) if error

      rows = scope.order(date: :desc, id: :desc).limit(limit).map { |op| operation_json(op) }
      json_response(rows)
    end
  end
end
