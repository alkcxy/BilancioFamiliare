json.extract! transfer, :id, :date, :year, :month, :day, :note, :created_at, :updated_at
# BigDecimal serializes as a string in JSON: emit a float like the operations
# partial does, or the frontend sums concatenate strings instead of adding
json.amount transfer.amount.to_f
json.sign transfer.sign
json.from_account_id transfer.from_account_id
json.to_account_id transfer.to_account_id
json.type_id transfer.type_id
json.type transfer.type ? { id: transfer.type.id, name: transfer.type.name } : nil
json.source_movement_id transfer.source_movement_id
json.adjustment transfer.adjustment?
json.direction transfer.direction
json.signed_amount Movement.signed_amount(transfer)
json.from_account Movement.facade_account_json(transfer.from_account)
json.to_account Movement.facade_account_json(transfer.to_account)
json.user transfer.user ? { id: transfer.user.id, name: transfer.user.name } : nil
if transfer.recurrence_rule
  r = transfer.recurrence_rule.rule.with_indifferent_access
  json.repeat transfer.recurrence_rule.active? ? 1 : 0
  json.interval_repeat r[:interval]
  json.type_repeat r[:type]&.to_s
  json.week_repeat r[:week]&.to_s
  json.wday_repeat r[:wday]&.to_s
  json.day_of_month_repeat r[:day_of_month]&.to_s
  json.last_date_repeat r[:last_date]
  json.suppressed r[:suppressed] || []
  json.realized transfer.realized_movements.sort_by(&:date).map { |m| { id: m.id, date: m.date.iso8601 } }
end
json.partial! "movements/recurrence_group", movement: transfer
