module Forwarding
  # The request forwarded to a destination: the webhook's method, body and headers as the sender
  # sent them, to the destination URL plus the path and query the webhook arrived with (so one
  # endpoint can feed /stripe and /github routes of the same app). Headers that describe the
  # connection to us rather than the webhook are left out. The destination's own headers are
  # added (replacing the sender's of the same name), then ours, including an idempotency key that
  # stays the same across retries.
  Request = Data.define(:method, :uri, :headers, :body) do
    SKIPPED_HEADERS = %w[
      host content-length connection keep-alive transfer-encoding te trailer upgrade proxy-authorization proxy-connection
      accept-encoding version x-real-ip x-request-id x-request-start true-client-ip cdn-loop forwarded via
    ].freeze
    SKIPPED_PREFIXES = %w[x-forwarded- cf- x-amzn- x-webhookhq-].freeze

    def self.build(event:, destination:, delivery_id:, attempt:)
      uri = destination.uri.dup
      uri.path = [ uri.path.delete_suffix("/"), event.path.presence ].compact.join("/").presence || "/"
      uri.query = [ uri.query.presence, event.query_string.presence ].compact.join("&").presence

      headers = event.headers.reject { |name, value| skip?(name, value) }
      destination.headers.each do |name, value|
        headers.delete_if { |existing, _| existing.casecmp?(name) }
        headers[name] = value
      end
      headers["Idempotency-Key"] ||= delivery_id unless headers.keys.any? { |name| name.casecmp?("Idempotency-Key") }
      headers.merge!(
        "X-WebhookHQ-Event-Id" => event.id, "X-WebhookHQ-Delivery-Id" => delivery_id, "X-WebhookHQ-Attempt" => attempt.to_s
      )
      new(method: event.http_method, uri:, headers:, body: event.body)
    end

    # Public: Builds the request for an edited replay (EditedRequest, stored on the delivery): its
    # method, path, query, headers and body, to the destination (with the destination's headers)
    # or the URL it was sent to.
    #
    # edit - The Hash of the edited request, with String keys ("method", "url", "path", "query",
    #        "headers", "body" in Base64).
    # destination - The Destination to send to, or nil to send to the edit's "url".
    # delivery_id - The String id of the delivery (also the idempotency key).
    # event_id - The String id of the event it was edited from.
    #
    # Returns the Request.
    def self.from_edit(edit, destination:, delivery_id:, event_id:)
      uri = (destination ? destination.uri : URI.parse(edit["url"])).dup
      uri.path = [ uri.path.delete_suffix("/"), edit["path"].presence ].compact.join("/").presence || "/"
      uri.query = [ uri.query.presence, edit["query"].presence ].compact.join("&").presence
      headers = edit["headers"].to_h.dup
      destination&.headers.to_h.each do |name, value|
        headers.delete_if { |existing, _| existing.casecmp?(name) }
        headers[name] = value
      end
      headers["Idempotency-Key"] ||= delivery_id unless headers.keys.any? { |name| name.casecmp?("Idempotency-Key") }
      headers.merge!("X-WebhookHQ-Event-Id" => event_id, "X-WebhookHQ-Delivery-Id" => delivery_id, "X-WebhookHQ-Attempt" => "1")
      new(method: edit["method"], uri:, headers:, body: Base64.decode64(edit["body"].to_s))
    end

    # Public: Masks the secrets in a URL: the password and the query values.
    #
    # uri - The URI (or URL String) to mask.
    #
    # Examples
    #
    #   Forwarding::Request.masked_url(URI("https://hook:s3cret@example.com/in?key=abc"))
    #   # => "https://hook:•••@example.com/in?key=•••"
    #
    # Returns the masked URL String, or the String given when it can't be parsed.
    def self.masked_url(uri)
      uri = (uri.is_a?(URI::Generic) ? uri : URI.parse(uri.to_s)).dup
      password, query = uri.password, uri.query
      uri.password = nil if password
      uri.query = uri.fragment = nil
      masked = uri.to_s
      masked = masked.sub("#{uri.user}@", "#{uri.user}:•••@") if password
      masked += "?#{query.split("&").map { |pair| "#{pair.split("=", 2).first}=•••" }.join("&")}" if query.present?
      masked
    rescue URI::InvalidURIError
      uri.to_s
    end

    # Public: Describes this request for the delivery's record (Delivery#record_sent!): the URL
    # with its secrets masked and the header names in the order they were sent. Header values
    # aren't kept: they come from the stored edit, or were the destination's (secrets).
    #
    # destination_headers - The Array of header name Strings set from the destination (default: []).
    #
    # Returns a Hash with String keys "url", "headers" and "destination_headers".
    def sent_record(destination_headers: [])
      { "url" => Request.masked_url(uri), "headers" => headers.keys, "destination_headers" => destination_headers }
    end

    # Public: Says whether a sender's header is left out of the forwarded request: connection and
    # proxy headers, and the endpoint's own secret header (stored masked).
    #
    # name - The String header name.
    # value - The String header value.
    #
    # Examples
    #
    #   Forwarding::Request.skip?("X-Forwarded-For", "203.0.113.7")
    #   # => true
    #
    # Returns true if the header is left out, else false.
    def self.skip?(name, value)
      name = name.downcase
      value == "[verified]" || SKIPPED_HEADERS.include?(name) || SKIPPED_PREFIXES.any? { |prefix| name.start_with?(prefix) }
    end
  end
end
