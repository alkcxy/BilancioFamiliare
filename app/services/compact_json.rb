# Compact JSON representations for the AI-facing consumers (the API v1
# endpoint and the MCP tools). Deliberately separate from the jbuilder views,
# which serve the HTML frontend with cache keys, urls and recurrence data.
module CompactJson
  module_function

  def operation_json(movement)
    json = movement.as_json(
      only: %i[id date note amount year month day],
      include: { type: { only: %i[id name] }, user: { only: %i[id name] } }
    )
    json["sign"] = movement.sign
    json["account_id"] = movement.account_id
    json["account"] = movement.account && { id: movement.account.id, name: movement.account.name, iban: movement.account.iban }
    json
  end

  def account_json(account)
    { id: account.id, name: account.name, kind: account.kind, iban: account.iban,
      opening_balance: account.opening_balance.to_f, opening_date: account.opening_date.to_s,
      allow_negative: account.allow_negative, balance: account.balance.to_f,
      user: account.user ? { id: account.user.id, name: account.user.name } : nil,
      description: account.description }
  end

  def transfer_json(transfer)
    { id: transfer.id, date: transfer.date.to_s, amount: transfer.amount.to_f, note: transfer.note,
      from_account: transfer.from_account ? { id: transfer.from_account.id, name: transfer.from_account.name } : nil,
      to_account: transfer.to_account ? { id: transfer.to_account.id, name: transfer.to_account.name } : nil,
      adjustment: transfer.adjustment?,
      user: transfer.user ? { id: transfer.user.id, name: transfer.user.name } : nil }
  end

  def type_json(type)
    { id: type.id, name: type.name, description: type.description, income: type.income,
      disabled: type.disabled, spending_roof: type.spending_roof&.to_f,
      master_type: type.master_type ? { id: type.master_type.id, name: type.master_type.name } : nil }
  end

  def user_json(user)
    { id: user.id, name: user.name, email: user.email, blocked: user.blocked }
  end
end
