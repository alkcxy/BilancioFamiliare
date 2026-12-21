# MCP tool: lists transfers with optional filters, as JSON.
class BilancioListTransfers < BilancioTool
  tool_name "bilancio_list_transfers"
  description "Elenca i trasferimenti tra conti (e gli aggiustamenti) di BilancioFamiliare con filtri opzionali per anno, mese e conto, in JSON."

  input_schema(
    properties: {
      year: { type: %w[integer string], description: "Anno, es. 2026" },
      month: { type: %w[integer string], description: "Mese 1-12 (si usa con year)" },
      account: { type: "string", description: "Nome o id del conto (origine o destinazione)" },
      limit: { type: %w[integer string], description: "Massimo risultati (default 50, max 200)" }
    }
  )

  class << self
    def call(**args)
      scope = Transfer.includes(:from_account, :to_account, :user)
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

        scope = scope.where(from_account_id: account.id).or(scope.where(to_account_id: account.id))
      end
      limit = args[:limit].present? ? parse_integer(args[:limit]) : 50
      return error_response("limite non valido: #{args[:limit].inspect}") if limit.nil? || limit < 1

      rows = scope.order(date: :desc, id: :desc).limit([limit, 200].min).map { |t| transfer_json(t) }
      json_response(rows)
    end
  end
end
