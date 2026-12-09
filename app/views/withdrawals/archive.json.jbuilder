cache_key = ['withdrawals-archive', Withdrawal.maximum(:updated_at), params[:page].to_i, params[:per_page].to_i]
paged_json json, cache_key: cache_key, collection: :withdrawals, records: @withdrawals, partial: 'withdrawals/withdrawal', as: :withdrawal
