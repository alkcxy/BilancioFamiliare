module PaginationHelper
  # Paginated envelope for index views: page/per_page/total plus the cached
  # collection. The caller's cache_key must include page and per_page.
  def paged_json(json, cache_key:, collection:, records:, partial:, as:)
    json.page @page
    json.per_page @per_page
    json.total @total
    json.cache! cache_key do
      json.set! collection do
        json.array! records, partial: partial, as: as
      end
    end
  end
end
