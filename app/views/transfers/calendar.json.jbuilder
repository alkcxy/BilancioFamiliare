json.array! @transfers do |transfer|
  json.partial! 'transfers/transfer', transfer: transfer
  json.type transfer.type ? { id: transfer.type.id, name: transfer.type.name } : nil
  if transfer.planned?
    json.planned true
    json.master_id transfer.recurrence_master_id
    json.rule_id transfer.recurrence_rule_id
  end
end
