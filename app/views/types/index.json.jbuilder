cache_key = ['types', Type.cache_stamp, Type.count, params[:page].to_i, params[:per_page].to_i]
paged_json json, cache_key: cache_key, collection: :types, records: @types, partial: 'types/type', as: :type
