cache_key = ['types', Type.maximum(:updated_at), Type.count, params[:page].to_i, params[:per_page].to_i]
json.page @page
json.per_page @per_page
json.total @total
json.cache! cache_key do
  json.types do
    json.array! @types, partial: 'types/type', as: :type
  end
end
