json.cache! [withdrawal, withdrawal.account].compact do
  json.extract! withdrawal, :id, :date, :note, :year, :month, :day, :user_id, :complete, :archive, :account_id, :auto, :created_at, :updated_at
  if withdrawal.account
    json.account do
      json.id withdrawal.account.id
      json.name withdrawal.account.name
      json.iban withdrawal.account.iban
      json.cash withdrawal.account.cash
    end
  else
    json.account nil
  end
  json.user do
    json.id withdrawal.user.id
    json.name withdrawal.user.name
  end
  json.amount withdrawal.amount.to_f
  json.remaining withdrawal.remaining_amount.to_f
  json.income_linked withdrawal.operations.any? { |op| op.sign == '+' }
  json.url withdrawal_url(withdrawal, format: :json)
  json.created_at withdrawal.created_at.to_i
  json.updated_at withdrawal.updated_at.to_i
  json.operations withdrawal.operations.to_a.sort_by { |op| [op.date, op.id] }.map { |op|
    { id: op.id, date: op.date, sign: op.sign, amount: op.amount.to_f, note: op.note }
  }
end
