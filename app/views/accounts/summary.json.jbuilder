json.accounts do
  json.array! @rows do |row|
    json.id row[:account].id
    json.name row[:account].name
    json.kind row[:account].kind
    json.balance row[:balance]
    json.last_activity_at row[:last_activity]&.iso8601
  end
end
json.total_balance @total_balance
json.cash_balance @cash_balance
json.totals_by_kind @totals_by_kind
