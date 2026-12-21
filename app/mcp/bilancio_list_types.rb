# MCP tool: lists the enabled categories (id and name) as JSON.
class BilancioListTypes < BilancioTool
  tool_name "bilancio_list_types"
  description "Elenca le categorie (types) abilitate di BilancioFamiliare con id, nome, descrizione e flag income/disabled, in JSON."

  class << self
    def call(**_args)
      json_response(Type.enabled.order(:name).map { |t| type_json(t) })
    end
  end
end
