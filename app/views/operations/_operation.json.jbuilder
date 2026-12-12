cache_key = operation.persisted? ? operation : [:planned, operation.recurrence_master_id, operation.date]
json.cache! cache_key do
  json.extract! operation, :id, :note, :sign, :type_id, :user_id, :account_id, :source_operation_id, :date, :year, :month, :day
  if operation.planned?
    json.planned true
    json.master_id operation.recurrence_master_id
    json.withdrawal_ids []
    json.withdrawals []
  else
    json.withdrawal_ids operation.withdrawal_ids
    json.withdrawals operation.withdrawals.map { |w|
      { id: w.id, date: w.date, amount: w.amount.to_f, remaining: w.remaining_amount.to_f }
    }
    if operation.recurrence_rule
      r = operation.recurrence_rule.rule.with_indifferent_access
      json.repeat operation.recurrence_rule.active? ? 1 : 0
      json.interval_repeat r[:interval]
      json.type_repeat r[:type]&.to_s
      json.week_repeat r[:week]&.to_s
      json.wday_repeat r[:wday]&.to_s
      json.day_of_month_repeat r[:day_of_month]&.to_s
      json.last_date_repeat r[:last_date]
      json.suppressed r[:suppressed] || []
      json.realized operation.realized_operations.order(:date).map { |o| { id: o.id, date: o.date.iso8601 } }
    end
  end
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
  json.url(operation.persisted? ? operation_url(operation, format: :json) : nil)
end
