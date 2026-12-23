json.extract! transfer, :id, :amount, :date, :year, :month, :day, :note, :created_at, :updated_at
json.from_account_id transfer.from_account_id
json.to_account_id transfer.to_account_id
json.type_id transfer.type_id
json.adjustment transfer.adjustment?
json.from_account transfer.from_account ? { id: transfer.from_account.id, name: transfer.from_account.name, kind: transfer.from_account.kind } : nil
json.to_account transfer.to_account ? { id: transfer.to_account.id, name: transfer.to_account.name, kind: transfer.to_account.kind } : nil
json.user transfer.user ? { id: transfer.user.id, name: transfer.user.name } : nil
