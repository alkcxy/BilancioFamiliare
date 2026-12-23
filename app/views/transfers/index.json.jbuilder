cache_key = ['transfers', Movement.cache_stamp, params[:page].to_i, params[:per_page].to_i]
paged_json json, cache_key: cache_key, collection: :transfers, records: @transfers, partial: 'transfers/transfer', as: :transfer
