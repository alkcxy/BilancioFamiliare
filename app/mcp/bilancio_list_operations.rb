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
      scope = Operation.includes(:type, :account, :user)
      if args[:year].present?
        year = parse_integer(args[:year])
        return error_response("anno non valido: #{args[:year].inspect}") if year.nil?

        scope = scope.where(year: year)
        if args[:month].present?
          month = parse_integer(args[:month])
          return error_response("mese non valido: #{args[:month].inspect}") if month.nil? || !(1..12).cover?(month)

          scope = scope.where(month: month)
        end
      end
      if args[:account].present?
        account = find_account(args[:account])
        return error_response("conto non trovato: #{args[:account]}") if account.nil?

        scope = scope.where(account_id: account.id)
      end
      if args[:type].present?
        type = find_type(args[:type], enabled_only: false)
        return error_response("categoria non trovata: #{args[:type]}") if type.nil?

        scope = scope.where(type_id: type.id)
      end
      scope = scope.where(sign: args[:sign]) if args[:sign].present?
      limit = args[:limit].present? ? parse_integer(args[:limit]) : 50
      return error_response("limite non valido: #{args[:limit].inspect}") if limit.nil? || limit < 1

      rows = scope.order(date: :desc, id: :desc).limit([limit, 200].min).map { |op| operation_json(op) }
      json_response(rows)
    end
  end
end
