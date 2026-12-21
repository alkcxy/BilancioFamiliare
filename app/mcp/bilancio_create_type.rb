# MCP tool: creates a category (type).
class BilancioCreateType < BilancioTool
  tool_name "bilancio_create_type"
  description "Crea una categoria (type) in BilancioFamiliare. income=true per le entrate; master_type indica la categoria padre (nome o id)."

  input_schema(
    properties: {
      name: { type: "string", description: "Nome della categoria (obbligatorio)" },
      description: { type: "string", description: "Descrizione (opzionale)" },
      income: { type: %w[boolean string], description: "Categoria di Entrate (default false)" },
      disabled: { type: %w[boolean string], description: "Categoria disabilitata (default false)" },
      master_type: { type: "string", description: "Nome o id della categoria padre (opzionale)" },
      spending_roof: { type: %w[string number], description: "Tetto di spesa (opzionale)" }
    },
    required: %w[name]
  )

  class << self
    def call(**args)
      attrs = { name: args[:name] }
      error = assign_bool(attrs, args, :income) ||
              assign_bool(attrs, args, :disabled) ||
              assign_type(attrs, args, :master_type, as: :master_type_id, enabled_only: false,
                                                     error_label: "categoria padre non trovata") ||
              assign_amount(attrs, args, :spending_roof, error_label: "tetto di spesa non valido")
      return error_response(error) if error

      assign_raw(attrs, args, :description)

      save_response(Type.new(attrs)) { |t| type_json(t) }
    end
  end
end
