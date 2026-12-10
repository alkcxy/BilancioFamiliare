json.accounts do
  json.array! @rows do |row|
    json.id row[:account].id
    json.name row[:account].name
    json.kind row[:account].kind
    json.balance row[:balance]
  end
end
json.total_balance @total_balance
json.cash_balance @cash_balance
