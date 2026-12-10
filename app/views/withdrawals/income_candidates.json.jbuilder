json.array! @withdrawals do |w|
  json.extract! w, :id, :date, :note, :user_id, :account_id, :auto
  json.amount w.amount.to_f
  if w.account
    json.account do
      json.id w.account.id
      json.name w.account.name
      json.cash w.account&.cash?
    end
  end
end
