class AddScopesToApiTokens < ActiveRecord::Migration[8.1]
  def change
    add_column :api_tokens, :scopes, :text
    reversible do |dir|
      dir.up { execute "UPDATE api_tokens SET scopes = '[\"expenses:create\"]'" }
    end
  end
end
