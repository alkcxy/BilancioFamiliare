json.cache! account do
  json.extract! account, :id, :name, :iban, :cash, :description, :created_at, :updated_at
  json.url account_url(account, format: :json)
end
