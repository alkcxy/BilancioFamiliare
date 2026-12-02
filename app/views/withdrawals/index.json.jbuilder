cache_key = ['withdrawals', Withdrawal.maximum(:updated_at)]
cache_key << params[:user_id] if params[:user_id]
json.cache! cache_key do
  json.array! @withdrawals, partial: 'withdrawals/withdrawal', as: :withdrawal
end
