# Gives every request our own request id (a new UUID), never one the caller chose, and returns it
# in X-Request-Id. Ingest answers carry it as X-WebhookHQ-Request-Id too, which a custom response
# can't change (EndpointResponse::RESERVED_HEADERS), and keep a custom response's own
# X-Request-Id if it sets one. Runs just before ActionDispatch::RequestId, which reads the id from
# INTERNAL_HEADER (config.action_dispatch.request_id_header) and would otherwise take a caller's
# X-Request-Id.
#
# A caller's own X-Request-Id is cleaned and logged once as client_request_id=, so either id
# finds the request, but it never becomes a tag or travels with the work.
class RequestIds
  INTERNAL_HEADER = "X-WHQ-Internal-Request-Id"
  INTERNAL_ENV = "HTTP_X_WHQ_INTERNAL_REQUEST_ID"
  INGEST_HEADER = "x-webhookhq-request-id"
  CLIENT_ID_LENGTH = 128
  CLIENT_ID_ENV = "whq.client_request_id".freeze

  # Public: Builds the middleware.
  #
  # app - The Rack application it wraps.
  def initialize(app) = @app = app

  # Public: Runs a request under a new request id and puts the id in the response's headers.
  #
  # env - The Hash Rack environment.
  #
  # Returns the Array Rack response: [status Integer, headers Hash, body].
  def call(env)
    request_id = SecureRandom.uuid
    env[INTERNAL_ENV] = request_id # replaces any value a caller sent under this name
    Current.request_id = request_id
    if (client_request_id = self.class.clean(env["HTTP_X_REQUEST_ID"]))
      env[CLIENT_ID_ENV] = client_request_id
      log_client_request_id(request_id, client_request_id) unless ingest?(env) # ingest puts it on its own line
    end

    status, headers, body = @app.call(env)
    headers.delete(INTERNAL_HEADER) || headers.delete(INTERNAL_HEADER.downcase)
    if ingest?(env)
      headers[INGEST_HEADER] = request_id # always ours, whatever a custom response says
      headers["x-request-id"] ||= request_id # unless the endpoint's custom response sets its own
    else
      headers["x-request-id"] = request_id
    end
    [ status, headers, body ]
  end

  # Public: Cleans a value a caller sent for the log: letters, digits, -, _ and . only, at most
  # CLIENT_ID_LENGTH characters, so it can't break or forge a line.
  #
  # value - The String header value, or nil.
  #
  # Examples
  #
  #   RequestIds.clean("evt 42\n[AUDIT]")  # => "evt42AUDIT"
  #   RequestIds.clean("  ")               # => nil
  #
  # Returns the cleaned String, or nil when nothing is left.
  def self.clean(value) = value.to_s.gsub(/[^A-Za-z0-9_.\-]/, "").first(CLIENT_ID_LENGTH).presence

  # Public: Builds the log tag for Cloudflare's CF-Ray header, to match Cloudflare's logs.
  #
  # value - The String header value, or nil (not behind Cloudflare).
  #
  # Returns the String tag ("cf_ray=8c1e…-FRA"), or nil.
  def self.cf_ray_tag(value) = (cleaned = clean(value)) && "cf_ray=#{cleaned}"

  private

  # Internal: Logs a caller's own X-Request-Id once, under our request id.
  #
  # request_id        - The String request id (ours).
  # client_request_id - The String cleaned id the caller sent.
  #
  # Returns true.
  def log_client_request_id(request_id, client_request_id)
    Rails.logger.tagged(request_id) { Rails.logger.info(WhqLog.line("Request carries a client id", client_request_id:)) }
  end

  # Internal: Tells whether a request came to the ingest host.
  #
  # env - The Hash Rack environment.
  #
  # Returns true or false.
  def ingest?(env) = env["HTTP_HOST"].to_s.split(":").first == Rails.configuration.x.hosts.ingest
end
