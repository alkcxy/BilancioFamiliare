cache_key = ['users', User.maximum(:updated_at), params[:page].to_i, params[:per_page].to_i]
json.page @page
json.per_page @per_page
json.total @total
json.cache! cache_key do
  json.users do
    json.array! @users, partial: 'users/user', as: :user
  end
end
