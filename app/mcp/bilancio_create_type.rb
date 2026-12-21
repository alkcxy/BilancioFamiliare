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
      attrs[:description] = args[:description] if args.key?(:description)
      %i[income disabled].each do |flag|
        next unless args.key?(flag)

        value = parse_bool(args[flag])
        return error_response("#{flag} non valido: #{args[flag].inspect}") if value.nil?

        attrs[flag] = value
      end
      if args[:master_type].present?
        master = find_type(args[:master_type], enabled_only: false)
        return error_response("categoria padre non trovata: #{args[:master_type]}") if master.nil?

        attrs[:master_type_id] = master.id
      end
      if args.key?(:spending_roof)
        roof = parse_amount(args[:spending_roof])
        return error_response("tetto di spesa non valido: #{args[:spending_roof].inspect}") if roof.nil?

        attrs[:spending_roof] = roof
      end

      type = Type.new(attrs)
      if type.save
        json_response(type_json(type))
      else
        error_response(type.errors.full_messages.join("; "))
      end
    end
  end
end
