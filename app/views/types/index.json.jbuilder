json.cache! ['types', Type.maximum(:updated_at), Type.count] do
  json.array! @types, partial: 'types/type', as: :type
end
