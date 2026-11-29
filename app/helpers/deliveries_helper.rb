# Showing destinations and deliveries.
module DeliveriesHelper
  DELIVERY_DOT_TITLES = { "succeeded" => "Delivered", "failed" => "A delivery failed", "pending" => "Being delivered",
                          "cancelled" => "Delivery cancelled" }.freeze

  # Public: Masks the secrets in a destination's URL: the password and the query values.
  #
  # destination - The Destination whose URL is shown.
  #
  # Examples
  #
  #   masked_destination_url(destination) # url: "https://hook:s3cret@example.com/in?key=abc"
  #   # => "https://hook:•••@example.com/in?key=•••"
  #
  # Returns the masked URL String, or the URL as stored when it can't be parsed.
  def masked_destination_url(destination)
    uri = destination.uri or return destination.url
    Forwarding::Request.masked_url(uri)
  end

  # Header names whose values are secrets: credentials and the signature headers Signatures knows,
  # plus any name that looks like one (an X-Api-Key typed into an edit).
  SECRET_HEADERS = (%w[authorization proxy-authorization cookie set-cookie svix-signature] + Signatures::SCHEMES.values.map { |scheme| scheme.header.downcase }).freeze
  SECRET_HEADER_PATTERN = /token|secret|key|auth|signature|cookie/i
  NOT_SECRET_HEADERS = %w[idempotency-key].freeze # the delivery id

  # What an edited replay sent, as the event page shows it: url is the masked URL (or the path, for
  # tunnel replays and replays sent before URLs were recorded), headers are name/value pairs with
  # secrets masked, body is the text body (nil when binary_size says it was binary).
  SentRequest = Data.define(:method, :url, :headers, :body, :binary_size, :content_type) do
    def json? = content_type.to_s.match?(/\bjson\b/i) || body.to_s.lstrip.start_with?("{", "[")

    def pretty_body
      json? ? JSON.pretty_generate(JSON.parse(body)) : body
    rescue JSON::ParserError
      body
    end
  end

  # Public: Says whether a header's value is a secret that's masked when shown.
  #
  # name - The String header name.
  #
  # Examples
  #
  #   secret_header?("X-Api-Key")
  #   # => true
  #
  # Returns true or false.
  def secret_header?(name)
    name = name.to_s.downcase
    !NOT_SECRET_HEADERS.include?(name) && (SECRET_HEADERS.include?(name) || name.match?(SECRET_HEADER_PATTERN))
  end

  # Public: Shows what an edited replay sent, from what ReplayJob recorded on its delivery when it
  # sent it (request["sent"]: the masked URL and the header names), never from the destination as
  # it is now. Values come from the stored edit and the delivery; the destination's headers and
  # secret headers (secret_header?) show as •••.
  #
  # delivery - The edited Delivery (Delivery#edited?).
  #
  # Returns a SentRequest.
  def sent_request(delivery)
    edit = delivery.request
    edited = edit["headers"].to_h
    ours = { "x-webhookhq-event-id" => delivery.event_id, "x-webhookhq-delivery-id" => delivery.id, "x-webhookhq-attempt" => "1" }
    sent = edit["sent"]
    from_destination = sent&.dig("destination_headers").to_a.map(&:downcase)
    headers = (sent ? sent["headers"] : edited.keys).map do |name|
      value = edited.find { |key, _| key.casecmp?(name) }&.last
      value = delivery.id if value.nil? && name.casecmp?("Idempotency-Key")
      value = ours[name.downcase] if ours.key?(name.downcase)
      [ name, from_destination.include?(name.downcase) || secret_header?(name) ? "•••" : value.to_s ]
    end
    body = Base64.decode64(edit["body"].to_s).force_encoding(Encoding::UTF_8)
    text = body.valid_encoding? && !body.include?("\u0000")
    SentRequest.new(method: edit["method"], url: sent ? sent["url"] : "/#{edit["path"]}#{"?#{edit["query"]}" if edit["query"].present?}", headers:,
                    body: (body if text), binary_size: (body.bytesize unless text), content_type: edited.find { |key, _| key.casecmp?("Content-Type") }&.last)
  end

  def delivery_dot_title(state) = DELIVERY_DOT_TITLES.fetch(state, state)

  # Public: Describes a delivery's current state for its status tag.
  #
  # delivery - The Delivery to describe.
  #
  # Examples
  #
  #   delivery_status(delivery)
  #   # => ["Delivered", "success", "HTTP 200 in 84 ms"]
  #
  # Returns an Array of the label String, the tag modifier String (or nil) and the
  # explanation String.
  def delivery_status(delivery)
    attempt = delivery.latest_attempt
    return single_try_status(delivery, attempt) if delivery.tunnel_id || delivery.edited?

    case delivery.state
    when "succeeded" then [ "Delivered", "success", attempt && "#{attempt_outcome(attempt)} in #{attempt["duration_ms"]} ms" ]
    when "failed" then [ "Failed", "error", [ "Gave up after #{pluralize(delivery.attempts_count, "attempt")}", attempt_outcome(attempt).presence ].compact.join(": ") ]
    when "cancelled" then [ "Cancelled", nil, "Not sent: the destination was removed." ]
    else pending_status(delivery, attempt)
    end
  end

  # Public: Describes the state of a delivery that's tried only once. Tunnels (whq listen) and
  # edited replays try once: send again to retry.
  #
  # delivery - The Delivery to a tunnel, or of an edited request.
  # attempt  - The Hash of its latest attempt, or nil when there's none yet.
  #
  # Returns an Array of the label String, the tag modifier String and the explanation String.
  def single_try_status(delivery, attempt)
    who = delivery.tunnel ? "Your app" : "The server"
    case delivery.state
    when "succeeded" then [ "Delivered", "success", "#{who} answered #{attempt_outcome(attempt)} in #{attempt["duration_ms"]} ms" ]
    when "failed"
      [ "Failed", "error", attempt ? "#{who} answered: #{attempt_outcome(attempt)}" : "The tunnel closed before your app answered." ]
    else [ "Sending", "processing", "On its way." ]
    end
  end

  def pending_status(delivery, attempt)
    if delivery.destination&.paused?
      [ "Waiting", "warning", "The destination is paused. This is sent when it's resumed." ]
    elsif attempt
      [ "Retrying", "warning", "#{attempt_outcome(attempt)}. Next try #{retry_time(delivery.next_attempt_at)}." ]
    else
      [ "Sending", "processing", "Being sent now." ]
    end
  end

  # Public: Summarizes the outcome of one delivery attempt.
  #
  # attempt - The attempt Hash ("status" or "error"), or nil.
  #
  # Examples
  #
  #   attempt_outcome({ "status" => 200 })
  #   # => "HTTP 200"
  #   attempt_outcome({ "error" => "Connection refused" })
  #   # => "Connection refused"
  #
  # Returns the outcome String, empty when there's no attempt.
  def attempt_outcome(attempt)
    return "" unless attempt

    attempt["status"] ? "HTTP #{attempt["status"]}" : attempt["error"].to_s
  end

  def retry_time(time)
    return "soon" if time.nil? || time.past?

    "in #{distance_of_time_in_words_to_now(time)}"
  end

  def attempt_time(attempt) = Time.zone.parse(attempt["at"])
end
