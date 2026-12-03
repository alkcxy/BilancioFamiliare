class RenameExpenseScopeInApiTokens < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE api_tokens SET scopes = REPLACE(scopes, '\"expenses:create\"', '\"operations:create\"') WHERE scopes LIKE '%expenses:create%'"
  end

  def down
    execute "UPDATE api_tokens SET scopes = REPLACE(scopes, '\"operations:create\"', '\"expenses:create\"') WHERE scopes LIKE '%operations:create%'"
  end
end
