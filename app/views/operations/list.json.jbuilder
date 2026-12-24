cache_key = ["operations-v2", Movement.cache_stamp_for(params[:year]), RecurrenceRule.cache_stamp, params[:year]]
cache_key << params[:month] if params[:month]
cache_key << params[:q] if params[:q]
json.cache! cache_key do
  json.array! @operations, partial: 'operations/operation', as: :operation
end
