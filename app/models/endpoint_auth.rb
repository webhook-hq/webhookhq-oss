# Checks a webhook against its endpoint's optional secret header, using only the cached endpoint
# data (Endpoint.lookup), so ingest still makes no extra query. For an Authorization header,
# "Bearer <secret>" and the bare secret both work. Secrets are compared as SHA-256 digests in
# constant time. Open endpoints (no header set) accept everything, as before.
module EndpointAuth
  module_function

  def digest(secret) = Digest::SHA256.hexdigest(secret.to_s)

  # Public: Checks a webhook against its endpoint's secret header.
  #
  # endpoint - The Hash from Endpoint.lookup (:auth_header_name, :auth_secret_digest).
  # request  - The ActionDispatch::Request of the webhook.
  #
  # Returns true when the endpoint is open or the request carries the right secret, else false.
  def allowed?(endpoint, request)
    name = endpoint[:auth_header_name]
    return true if name.blank?

    value = request.headers[name].to_s
    value = value.delete_prefix("Bearer ") if name.casecmp?("Authorization")
    value.present? && ActiveSupport::SecurityUtils.secure_compare(digest(value), endpoint[:auth_secret_digest].to_s)
  end
end
