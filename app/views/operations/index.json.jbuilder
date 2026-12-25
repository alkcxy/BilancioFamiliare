cache_key = ["operations-page-v2", Movement.cache_stamp_for(params[:year]), RecurrenceRule.cache_stamp, params[:year], params[:month], params[:type_id], params[:page].to_i, params[:per_page].to_i]
cache_key << params[:q] if params[:q]
paged_json json, cache_key: cache_key, collection: :operations, records: @operations, partial: 'operations/operation', as: :operation
