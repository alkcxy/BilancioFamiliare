cache_key = ['operations-page', Operation.maximum_update(params[:year]), params[:year], params[:month], params[:type_id], params[:page].to_i, params[:per_page].to_i]
cache_key << params[:q] if params[:q]
json.page @page
json.per_page @per_page
json.total @total
json.cache! cache_key do
  json.operations do
    json.array! @operations, partial: 'operations/operation', as: :operation
  end
end
