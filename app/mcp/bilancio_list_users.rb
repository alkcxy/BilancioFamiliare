# MCP tool: lists the users.
class BilancioListUsers < BilancioTool
  tool_name "bilancio_list_users"
  description "Elenca gli utenti di BilancioFamiliare con id, nome, email e flag blocked, in JSON."

  class << self
    def call(**_args)
      json_response(User.order(:name).map { |u| user_json(u) })
    end
  end
end
