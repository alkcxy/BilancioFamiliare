json.cache! ['accounts', Account.maximum(:updated_at), Account.count] do
  json.array! @accounts, partial: 'accounts/account', as: :account
end
