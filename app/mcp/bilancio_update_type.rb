# MCP tool: updates an existing category (type), found by id or name.
class BilancioUpdateType < BilancioTool
  tool_name "bilancio_update_type"
  description "Modifica una categoria (type) esistente di BilancioFamiliare, cercata per id o per nome, nei campi passati: name, description, income, disabled, master_type, spending_roof."

  input_schema(
    properties: {
      id: { type: %w[integer string], description: "Id della categoria (alternativa a name)" },
      name: { type: "string", description: "Nome attuale della categoria (alternativa a id); con new_name rinomina" },
      new_name: { type: "string", description: "Nuovo nome della categoria" },
      description: { type: "string", description: "Nuova descrizione" },
      income: { type: %w[boolean string], description: "Categoria di entrate" },
      disabled: { type: %w[boolean string], description: "Abilita/disabilita la categoria" },
      master_type: { type: "string", description: "Nome o id della categoria padre" },
      spending_roof: { type: %w[string number], description: "Nuovo tetto di spesa" }
    }
  )

  class << self
    def call(**args)
      type = find_type(args[:id].presence || args[:name], enabled_only: false)
      return error_response("categoria non trovata: #{args[:id].presence || args[:name]}") if type.nil?

      attrs = {}
      attrs[:name] = args[:new_name] if args.key?(:new_name)
      attrs[:description] = args[:description] if args.key?(:description)
      %i[income disabled].each do |flag|
        next unless args.key?(flag)

        value = parse_bool(args[flag])
        return error_response("#{flag} non valido: #{args[flag].inspect}") if value.nil?

        attrs[flag] = value
      end
      if args.key?(:master_type)
        master = find_type(args[:master_type], enabled_only: false)
        return error_response("categoria padre non trovata: #{args[:master_type]}") if master.nil?

        attrs[:master_type_id] = master.id
      end
      if args.key?(:spending_roof)
        roof = parse_amount(args[:spending_roof])
        return error_response("tetto di spesa non valido: #{args[:spending_roof].inspect}") if roof.nil?

        attrs[:spending_roof] = roof
      end
      return error_response("nessun campo da aggiornare") if attrs.empty?

      if type.update(attrs)
        json_response(type_json(type.reload))
      else
        error_response(type.errors.full_messages.join("; "))
      end
    end
  end
end
