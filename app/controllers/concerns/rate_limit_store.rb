# The store for Rails' rate_limit: Rails.cache as it is at each request. rate_limit keeps the store
# it's given when the class loads; in production that's the same one, and specs can swap in another
# (the test environment's cache is a null store, which never limits).
module RateLimitStore
  # Public: Counts one more try in Rails.cache.
  #
  # Returns the Integer count, or nil when the cache is unavailable.
  def self.increment(...) = Rails.cache.increment(...)
end
