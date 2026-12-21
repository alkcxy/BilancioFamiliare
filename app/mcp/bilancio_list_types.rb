# MCP tool: elenca le categorie abilitate (id e nome) in formato JSON.
class BilancioListTypes < MCP::Tool
  tool_name "bilancio_list_types"
  description "Elenca le categorie (types) abilitate di BilancioFamiliare con id e nome, in JSON."

  class << self
    def call
      types = Type.where(disabled: [false, nil]).order(:name).map { |t| { id: t.id, name: t.name } }
      MCP::Tool::Response.new([{ type: "text", text: JSON.generate(types) }])
    end
  end
end
