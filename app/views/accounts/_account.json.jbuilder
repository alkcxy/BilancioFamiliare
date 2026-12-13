json.cache! [account, account.user, @balance_stamp] do
  json.extract! account, :id, :name, :iban, :kind, :allow_negative, :opening_date, :user_id, :description, :created_at, :updated_at
  json.opening_balance account.opening_balance.to_f
  json.user account.user ? { id: account.user.id, name: account.user.name } : nil
  json.balance(@balances ? @balances[account.id] : account.balance)
  json.last_activity_at((@last_activity ? @last_activity[account.id] : account.last_activity_date)&.iso8601)
  json.url account_url(account, format: :json)
end
