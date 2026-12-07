cache_key = ['withdrawals', Withdrawal.maximum(:updated_at), params[:page].to_i, params[:per_page].to_i]
cache_key << params[:user_id] if params[:user_id]
json.page @page
json.per_page @per_page
json.total @total
json.cache! cache_key do
  json.withdrawals do
    json.array! @withdrawals, partial: 'withdrawals/withdrawal', as: :withdrawal
  end
end
