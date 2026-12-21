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
      error = assign_bool(attrs, args, :income) ||
              assign_bool(attrs, args, :disabled) ||
              assign_type(attrs, args, :master_type, as: :master_type_id, enabled_only: false,
                                                     error_label: "categoria padre non trovata") ||
              assign_amount(attrs, args, :spending_roof, error_label: "tetto di spesa non valido")
      return error_response(error) if error

      assign_raw(attrs, args, :description)

      update_response(type, attrs) { |t| type_json(t) }
    end
  end
end
