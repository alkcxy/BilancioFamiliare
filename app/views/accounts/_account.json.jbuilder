json.cache! account do
  json.extract! account, :id, :name, :iban, :kind, :allow_negative, :opening_balance, :opening_date, :user_id, :description, :created_at, :updated_at
json.balance(@balances ? @balances[account.id] : account.balance)
  json.url account_url(account, format: :json)
end
