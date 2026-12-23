json.array! @transfers do |transfer|
  json.partial! 'transfers/transfer', transfer: transfer
  json.type transfer.type ? { id: transfer.type.id, name: transfer.type.name } : nil
  if transfer.planned?
    json.planned true
    json.master_id transfer.recurrence_master_id
  end
end
