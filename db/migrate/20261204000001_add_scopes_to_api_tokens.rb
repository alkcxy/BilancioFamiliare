class AddScopesToApiTokens < ActiveRecord::Migration[8.1]
  def change
    add_column :api_tokens, :scopes, :text
    reversible do |dir|
      dir.up { execute "UPDATE api_tokens SET scopes = '[\"types:read\",\"users:read\",\"operations:read\",\"withdrawals:read\"]'" }
    end
  end
end
