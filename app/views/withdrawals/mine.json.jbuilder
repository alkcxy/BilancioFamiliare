json.cache! ['withdrawals-mine', @current_user[0]["user"]["id"], Withdrawal.maximum(:updated_at)] do
  json.array! @withdrawals, partial: 'withdrawals/withdrawal', as: :withdrawal
end
