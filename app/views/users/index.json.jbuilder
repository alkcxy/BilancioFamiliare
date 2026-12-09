cache_key = ['users', User.maximum(:updated_at), params[:page].to_i, params[:per_page].to_i]
paged_json json, cache_key: cache_key, collection: :users, records: @users, partial: 'users/user', as: :user
