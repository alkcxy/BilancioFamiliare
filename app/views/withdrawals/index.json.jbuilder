cache_key = ['withdrawals', Withdrawal.maximum(:updated_at), params[:page].to_i, params[:per_page].to_i]
cache_key << params[:user_id] if params[:user_id]
paged_json json, cache_key: cache_key, collection: :withdrawals, records: @withdrawals, partial: 'withdrawals/withdrawal', as: :withdrawal
