# What ingest answers: a verification handshake (VerificationHandshake), else the
# endpoint's custom response, else 200 with an empty body. The custom response
# travels in the cached endpoint lookup, so it costs no query.
#
# Bodies are written by customers and served from our ingest domain, so every reply here is sent
# with nosniff and a sandboxing Content-Security-Policy: browsers won't run scripts or submit
# forms from it, and it can't be used to host pages.
module EndpointResponse
  MAX_DELAY_MS = 5_000
  MAX_BODY = 16.kilobytes
  # Delays hold a web server thread, which ingest, the app and the API share, so they're best
  # effort: at most MAX_PROCESS_DELAYS wait at once in a process (counted in memory, so this
  # holds without Valkey), MAX_ORGANIZATION_DELAYS per organization and MAX_ENDPOINT_DELAYS per
  # endpoint (counted in Valkey across processes). Any other reply, and every reply while Valkey
  # can't count, goes straight away.
  MAX_PROCESS_DELAYS = 2
  MAX_ORGANIZATION_DELAYS = 3
  MAX_ENDPOINT_DELAYS = 2
  PROCESS_DELAYS = Concurrent::AtomicFixnum.new(0)
  SECURITY_HEADERS = { "X-Content-Type-Options" => "nosniff", "Content-Security-Policy" => "sandbox; default-src 'none'" }.freeze
  # Headers customers can't set: about the connection, cookies on our domain, redirects (our domain
  # would become an open redirect), the ones above, or our request id (RequestIds).
  RESERVED_HEADERS = %w[content-length transfer-encoding connection keep-alive te upgrade trailer set-cookie location refresh
                        content-security-policy x-content-type-options strict-transport-security x-webhookhq-request-id].freeze

  Reply = Data.define(:status, :headers, :body, :delay_ms)

  module_function

  # Public: Builds the custom response from the cached lookup.
  #
  # endpoint - The Hash from Endpoint.lookup (its :response).
  #
  # Returns a Reply, or nil for the default reply.
  def for(endpoint)
    response = endpoint[:response] or return
    Reply.new(status: response[:status] || 200, headers: response[:headers] || {}, body: response[:body].to_s, delay_ms: response[:delay_ms].to_i)
  end

  # Public: Waits before replying, while fewer than MAX_PROCESS_DELAYS replies of this process,
  # MAX_ORGANIZATION_DELAYS of the organization's and MAX_ENDPOINT_DELAYS of the endpoint's are
  # waiting; otherwise, or when Valkey can't count, it answers straight away.
  #
  # endpoint - The Hash from Endpoint.lookup (its :id and :organization_id).
  # delay_ms - The Integer delay in milliseconds, capped at MAX_DELAY_MS.
  #
  # Returns "waited", "skipped" (a cap was reached or Valkey is unavailable), or nil without a
  # delay.
  def delay(endpoint, delay_ms)
    return unless delay_ms.positive?

    taken = []
    return "skipped" unless take_process_slot(taken) &&
                            take_shared_slot(taken, "response-delays/organizations/#{endpoint[:organization_id]}", MAX_ORGANIZATION_DELAYS) &&
                            take_shared_slot(taken, "response-delays/#{endpoint[:id]}", MAX_ENDPOINT_DELAYS)

    sleep([ delay_ms, MAX_DELAY_MS ].min / 1000.0)
    "waited"
  ensure
    taken&.each { it == :process ? PROCESS_DELAYS.decrement : Rails.cache.decrement(it, 1) }
  end

  def take_process_slot(taken)
    if PROCESS_DELAYS.increment > MAX_PROCESS_DELAYS
      PROCESS_DELAYS.decrement
      return false
    end
    taken << :process
  end
  private_class_method :take_process_slot

  # A nil count means Valkey didn't answer: fail closed, since nothing else would bound delays.
  #
  # Returns true when the count is within limit (the slot is in taken either way once counted).
  def take_shared_slot(taken, key, limit)
    waiting = Rails.cache.increment(key, 1, expires_in: 1.minute) or return false
    taken << key
    waiting <= limit
  end
  private_class_method :take_shared_slot
end
