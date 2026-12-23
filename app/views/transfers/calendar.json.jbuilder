json.array! @transfers do |transfer|
  json.partial! 'transfers/transfer', transfer: transfer
  if transfer.planned?
    json.planned true
    json.master_id transfer.recurrence_master_id
  end
end
