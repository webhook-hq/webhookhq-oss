# Receives webhooks at in.webhookhq.test/<organization>/<endpoint>[/any/path], any HTTP method. A bare API
# controller: no sessions, cookies, CSRF, views or parsed params (IngestRawBody). The path is
# kept short on purpose: one cached endpoint lookup and one insert, then 200; EventProcessor
# does the rest. It never answers 5xx: if Postgres fails, the webhook goes to the local spool
# (IngestFallback) and is still accepted.
module Ingest
  class WebhooksController < ActionController::API
    MAX_BODY_SIZE = 2.megabytes

    wrap_parameters false

    def receive
      endpoint = Endpoint.lookup(params[:organization_slug], params[:slug])
      return refused("unknown_endpoint") { head(:not_found) } unless endpoint
      return refused("too_large", endpoint) { head(:content_too_large) } if request.content_length.to_i > MAX_BODY_SIZE
      return bin_refusal(endpoint) if endpoint[:bin] && (bin_expired?(endpoint) || !Bin.accept_event?(endpoint[:id]))

      return refuse(endpoint) unless EndpointAuth.allowed?(endpoint, request)

      attributes = event_attributes(endpoint, masked_header: endpoint[:auth_header_name])
      error = fallback = nil
      begin
        Receiver.store(attributes)
      rescue ActiveRecord::ActiveRecordError, PG::Error => error
        fallback = IngestFallback.store(attributes)
      end
      reply(endpoint)
      log_accepted(endpoint, attributes[:id], error, fallback)
    end

    private

    # A verification handshake, the endpoint's custom response, or 200 with an empty body
    # (EndpointResponse). Sent after the webhook is stored.
    def reply(endpoint)
      if (handshake = VerificationHandshake.reply(request))
        return send_reply(handshake.status, { "Content-Type" => handshake.content_type }, handshake.body)
      end
      return bin_browser_note(endpoint) if endpoint[:bin] && browser?
      return head(:ok) unless (custom = EndpointResponse.for(endpoint))

      @delay = EndpointResponse.delay(endpoint, custom.delay_ms)
      send_reply(custom.status, custom.headers, custom.body)
    end

    def send_reply(status, headers, body)
      headers.each { |name, value| response.headers[name] = value }
      response.headers.merge!(EndpointResponse::SECURITY_HEADERS)
      render plain: body, status:, content_type: headers.find { |name, _| name.casecmp?("Content-Type") }&.last || "text/plain"
    end

    # Someone opened an instant bin's capture URL in a browser: the GET is stored like any webhook,
    # and the reply says where to see it instead of a blank page. Plain text, no query: providers
    # don't ask for HTML, so their replies don't change.
    def bin_browser_note(endpoint)
      viewer = public_url(Rails.configuration.x.hosts.app, "/bins/#{params[:slug]}")
      send_reply(200, { "Content-Type" => "text/plain; charset=utf-8" },
                 "Received by WebhookHQ.\n\nThis URL captures webhooks; opening it in a browser just sent it one.\n" \
                 "See what it received at #{viewer}\n(in another browser, you'll need the bin's token).\n")
    end

    # A URL on another of the app's hosts, with the scheme and port people reach ingest on.
    def public_url(host, path) = URI(Rails.configuration.x.ingest_url).tap { it.host = host }.to_s + path

    def browser? = request.get? && request.headers["Accept"].to_s.include?("text/html")

    def bin_expired?(endpoint) = endpoint[:expires_at] && endpoint[:expires_at] <= Time.current.to_i

    # Instant bins: gone once expired, and at most Bin::DAILY_LIMIT webhooks a day (UTC).
    def bin_refusal(endpoint)
      if bin_expired?(endpoint)
        return refused("bin_expired", endpoint) do
          render(plain: "This bin has expired. Create a new one at #{public_url(Rails.configuration.x.hosts.root, "/new")}\n", status: :gone)
        end
      end

      response.headers["Retry-After"] = (Time.current.utc.tomorrow.beginning_of_day - Time.current).ceil.to_s
      refused("bin_daily_limit", endpoint, level: :warn) do
        render plain: "This bin has received #{Bin::DAILY_LIMIT} webhooks today. Sign up for an account for more.\n", status: :too_many_requests
      end
    end

    # Refused requests aren't stored (so they can't fill the event list), only counted.
    def refuse(endpoint)
      EndpointRejections.record(endpoint[:id])
      refused("endpoint_auth", endpoint) { head :unauthorized }
    end

    # Internal: Leaves the line for an accepted webhook (CLAUDE.md, Logging), with
    # delay=waited|skipped when the custom response has a delay (EndpointResponse.delay). A spooled one
    # (IngestFallback) is a warning: accepted, but Postgres failed, and IngestSpoolReplayJob
    # stores it later; the line says so (fallback=spool). One the spool couldn't keep either is
    # an error: the sender got its usual reply, but the webhook is lost (spool_error= says why).
    #
    # endpoint - The Hash endpoint from Endpoint.lookup.
    # event_id - The String id of the stored (or spooled) event.
    # error    - The Exception Postgres raised, or nil when the event was stored.
    # fallback - The Hash IngestFallback.store returned, or nil when the event was stored.
    #
    # Returns nothing.
    def log_accepted(endpoint, event_id, error, fallback)
      ids = ingest_ids(endpoint).merge(event_id:, status: response.status)
      if fallback&.dig(:fallback) == "lost"
        log_line(:error, "Webhook lost, the database and the spool failed", **ids, error: error.class.name, **fallback)
      elsif error
        log_line(:warn, "Webhook spooled, the database failed", **ids, error: error.class.name, **fallback)
      else
        log_line(:info, "Webhook accepted", **ids, outcome: "ok", delay: @delay)
      end
    end

    # Internal: Answers a refused webhook and leaves the line saying why.
    #
    # reason   - The String reason: "unknown_endpoint", "too_large", "bin_expired",
    #            "bin_daily_limit" or "endpoint_auth".
    # endpoint - The Hash endpoint from Endpoint.lookup, or nil when there's none (default: nil).
    # level    - The Symbol log level (default: :info; rate limits are :warn).
    #
    # Yields to render the answer.
    #
    # Returns nothing.
    def refused(reason, endpoint = nil, level: :info)
      yield
      log_line(level, "Webhook refused", reason:, **(endpoint ? ingest_ids(endpoint) : {}), status: response.status)
    end

    # Internal: Leaves the webhook's one line for IngestRawBody, which writes it, with the
    # duration, once the request is done (Rails' own request lines are silenced on this host):
    # the reason first, then request_details, the pairs and the caller's cleaned X-Request-Id.
    #
    # level   - The Symbol log level.
    # message - The String sentence ("Webhook accepted", "Webhook refused", ...).
    # pairs   - The Hash of key=value pairs (reason, ids, status, outcome or error).
    #
    # Returns nothing.
    def log_line(level, message, **pairs)
      reason = pairs.delete(:reason)
      line = WhqLog.line(message, reason:, **request_details, **pairs, client_request_id: request.env[RequestIds::CLIENT_ID_ENV])
      request.env[IngestRawBody::LOG_LINE] = [ level, line ]
    end

    # Internal: Lists what troubleshooting needs without a lookup: the URL's slugs (not personal;
    # capped, since an unknown URL can be anything), the method, and the body's size and media
    # type. Never the rest of the path, the query, headers or body.
    #
    # Returns the Hash of key=value pairs.
    def request_details
      { organization: params[:organization_slug].to_s.first(100), endpoint: params[:slug].to_s.first(100),
        method: request.request_method, bytes: request.content_length.to_i,
        content_type: request.media_type.to_s[%r{\A[\w.+-]+/[\w.+-]+}] }
    end

    # Internal: Lists an endpoint's organization, workspace and endpoint ids for the line.
    #
    # endpoint - The Hash endpoint from Endpoint.lookup.
    #
    # Returns the Hash of key=value pairs.
    def ingest_ids(endpoint)
      { organization_id: endpoint[:organization_id], workspace_id: endpoint[:workspace_id], endpoint_id: endpoint[:id] }
    end

    def event_attributes(endpoint, masked_header: nil)
      body = request.raw_post.to_s.b
      {
        id: SecureRandom.uuid, received_at: Time.current,
        organization_id: endpoint[:organization_id], workspace_id: endpoint[:workspace_id], endpoint_id: endpoint[:id],
        http_method: request.request_method, path: utf8(params[:path]), query_string: utf8(request.query_string),
        headers: received_headers(masked_header), content_type: request.content_type&.then { utf8(it) }, body: body.presence, body_size: body.bytesize,
        source_ip: request.remote_ip, request_id: request.request_id
      }
    end

    # Request headers as the sender sent them (Rack keeps them as HTTP_X_GITHUB_EVENT etc.). The
    # header that carried the endpoint's credentials is masked, so the secret is never stored.
    def received_headers(masked_header = nil)
      request.headers.env.each_with_object({}) do |(key, value), headers|
        name = if key.start_with?("HTTP_") then key.delete_prefix("HTTP_")
        elsif %w[CONTENT_TYPE CONTENT_LENGTH].include?(key) then key
        end
        next unless name && name != "VERSION"

        name = name.split("_").map(&:capitalize).join("-")
        headers[name] = masked_header&.casecmp?(name) ? "[verified]" : utf8(value)
      end
    end

    # Text Postgres and JSON can take: senders' bytes as UTF-8, with any byte that isn't valid
    # UTF-8 replaced by U+FFFD (headers may carry Latin-1 or garbage, which would otherwise fail
    # the insert and the fallback alike). ASCII, nearly every value, is kept as it is. Bodies are
    # bytes and never go through this.
    def utf8(value)
      value = value.to_s
      return value if value.ascii_only? || (value.encoding == Encoding::UTF_8 && value.valid_encoding?)

      value.dup.force_encoding(Encoding::UTF_8).scrub
    end
  end
end
