cache_key = ['accounts', Account.maximum(:updated_at), Account.count, @balance_stamp, params[:page].to_i, params[:per_page].to_i]
paged_json json, cache_key: cache_key, collection: :accounts, records: @accounts, partial: 'accounts/account', as: :account
