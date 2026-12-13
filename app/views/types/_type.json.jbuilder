json.cache! [type, type.master_type].compact do
  json.extract! type, :id, :name, :description, :spending_limit, :created_at, :updated_at, :master_type_id, :disabled, :income
  if type.spending_roof
    json.spending_roof type.spending_roof.to_f
  end
  json.master_type type.master_type
  json.url type_url(type, format: :json)
end
