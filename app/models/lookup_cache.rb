# Ingest's cached lookups (Endpoint.lookup, Organization.id_for_slug): what's found is kept for
# HIT_TTL, and a URL that finds nothing is remembered as a miss for MISS_TTL, so a sender (or
# anyone) hammering an unknown URL costs no query after the first. The callers' records delete
# their keys when they're created, renamed or destroyed, so a new endpoint works at once.
# Random URLs still cost a query each; a rate limit at your reverse proxy or CDN can go in front for those.
module LookupCache
  HIT_TTL = 1.hour
  MISS_TTL = 30.seconds

  module_function

  # Public: Reads a lookup from Rails.cache, or runs it and caches what it found (or the miss).
  # When Valkey is unavailable, every call runs the block, as before.
  #
  # key - The String cache key; the record it describes deletes it on change.
  #
  # Examples
  #
  #   LookupCache.fetch(slug_lookup_key(slug)) { where(slug:).pick(:id) }
  #
  # Yields to look the value up; nil means there's nothing there.
  #
  # Returns the value, or nil for a miss.
  def fetch(key)
    case (cached = Rails.cache.read(key))
    when false then nil
    when nil
      yield.tap { |found| Rails.cache.write(key, found.nil? ? false : found, expires_in: found.nil? ? MISS_TTL : HIT_TTL) }
    else cached
    end
  end
end
