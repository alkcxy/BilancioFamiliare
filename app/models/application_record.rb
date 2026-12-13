class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true

  scope :id_and_maximum_updated_at, -> { select("#{name.downcase.pluralize}.id, max(#{name.downcase.pluralize}.updated_at) max_updated_at").first }

  # Cache-invalidation stamp for view/controller cache keys. updated_at has
  # second precision in the schema, so count + max(id) cover writes within
  # the same second that a bare timestamp would miss.
  def self.cache_stamp
    [count, maximum(:id), maximum(:updated_at)&.to_i]
  end
end
