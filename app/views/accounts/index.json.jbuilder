cache_key = ['accounts', Account.maximum(:updated_at), Account.count, params[:page].to_i, params[:per_page].to_i]
json.page @page
json.per_page @per_page
json.total @total
json.cache! cache_key do
  json.accounts do
    json.array! @accounts, partial: 'accounts/account', as: :account
  end
end
