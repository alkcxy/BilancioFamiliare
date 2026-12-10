json.cache! operation do
  json.extract! operation, :id, :note, :sign, :type_id, :user_id, :account_id, :date, :year, :month, :day
  json.withdrawal_ids operation.withdrawal_ids
  json.withdrawals operation.withdrawals.map { |w|
    { id: w.id, date: w.date, amount: w.amount.to_f, remaining: w.remaining_amount.to_f }
  }
  json.type do
    json.id operation.type.id
    json.name operation.type.name
    if operation.type.spending_roof
      json.spending_roof operation.type.spending_roof.to_f
    end
    if operation.type.spending_limit
      json.spending_limit operation.type.spending_limit
    end
  end
  json.user do
    json.id operation.user.id
    json.name operation.user.name
  end
  if operation.account
    json.account do
      json.id operation.account.id
      json.name operation.account.name
      json.iban operation.account.iban
      json.cash operation.account&.cash?
    end
  end
  json.amount operation.amount.to_f
  json.created_at operation.created_at.to_i
  json.updated_at operation.updated_at.to_i
  json.url operation_url(operation, format: :json)
end
