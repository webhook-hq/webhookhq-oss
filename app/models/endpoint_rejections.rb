# Requests an endpoint refused (missing or wrong secret header), counted per
# hour in the cache (Valkey in production), never in Postgres: a flood of junk shouldn't cost
# database writes. Only shown as a recent count on the endpoint page.
module EndpointRejections
  module_function

  def record(endpoint_id, at: Time.current)
    Rails.cache.increment(key(endpoint_id, at), 1, expires_in: 25.hours)
  end

  def last_day(endpoint_id, now: Time.current)
    keys = (0..23).map { |hours| key(endpoint_id, now - hours.hours) }
    Rails.cache.read_multi(*keys).values.sum(&:to_i)
  end

  def key(endpoint_id, at) = "endpoint-rejections/#{endpoint_id}/#{at.utc.strftime("%Y%m%d%H")}"
end
