# What a webhook is, for the event list: its type ("invoice.paid", "push") and who sent it
# ("Stripe", "GitHub"), from well-known headers (then the User-Agent, for the sender) and common
# body fields. Worked out once per
# event by EventProcessor, not at ingest and not on every page view.
module EventSummary
  # Sender by header, checked in order: [header, sender, header holding the event type].
  SENDERS = [
    [ "X-Github-Event", "GitHub", "X-Github-Event" ],
    [ "X-Gitlab-Event", "GitLab", "X-Gitlab-Event" ],
    [ "X-Shopify-Topic", "Shopify", "X-Shopify-Topic" ],
    [ "X-Event-Key", "Bitbucket", "X-Event-Key" ],
    [ "Linear-Event", "Linear", "Linear-Event" ],
    [ "Sentry-Hook-Resource", "Sentry", "Sentry-Hook-Resource" ],
    [ "X-Netlify-Event", "Netlify", "X-Netlify-Event" ],
    [ "Stripe-Signature", "Stripe", nil ],
    [ "X-Razorpay-Signature", "Razorpay", nil ],
    [ "Paypal-Transmission-Id", "PayPal", nil ],
    [ "X-Square-Hmacsha256-Signature", "Square", nil ],
    [ "X-Zm-Signature", "Zoom", nil ],
    [ "Calendly-Webhook-Signature", "Calendly", nil ],
    [ "Typeform-Signature", "Typeform", nil ],
    [ "X-Twilio-Email-Event-Webhook-Signature", "SendGrid", nil ],
    [ "X-Vercel-Signature", "Vercel", nil ],
    [ "X-Atlassian-Webhook-Identifier", "Jira", nil ],
    [ "X-Vizion-Signature", "Vizion", nil ],
    [ "X-Portcast-Signature", "Portcast", nil ],
    [ "X-Slack-Signature", "Slack", nil ],
    [ "X-Twilio-Signature", "Twilio", nil ],
    [ "Paddle-Signature", "Paddle", nil ],
    [ "X-Hubspot-Signature", "HubSpot", nil ],
    [ "Svix-Id", "Svix", nil ],
    [ "Webhook-Id", nil, nil ]
  ].freeze
  # When no header gives the sender away: User-Agents some providers send, checked in order.
  # Generic HTTP clients (curl, Go, Python) aren't senders, so they're left out.
  USER_AGENTS = [
    [ /\AGitHub-Hookshot\//, "GitHub" ], [ %r{\AStripe/}, "Stripe" ], [ /\AShopify-Captain-Hook/, "Shopify" ],
    [ /\ARazorpay/i, "Razorpay" ], [ /\ABitbucket-Webhooks/, "Bitbucket" ], [ /\AGitLab\//, "GitLab" ],
    [ /\AAtlassian/, "Atlassian" ], [ /\ASlackbot/, "Slack" ], [ /\ATwilioProxy/, "Twilio" ], [ /\APayPal/, "PayPal" ]
  ].freeze
  # Senders whose bodies carry no event field, named by their shape instead. Portcast pushes the
  # same body as its GET endpoints: terminal data has these top-level keys, everything else is a
  # tracking update (Portcast's Push API docs).
  TYPE_BY_SHAPE = {
    "Portcast" => ->(json) { json.is_a?(Hash) && %w[container_metadata journey].all? { json.key?(it) } ? "terminal_data" : "tracking_update" }
  }.freeze
  BODY_TYPE_KEYS = %w[type event event_type eventType webhookEvent payload_type topic kind].freeze
  # Objects some senders wrap the event's details in ({"meta": {"event_type": ...}}), looked in
  # (any of BODY_TYPE_KEYS) when the top level has no type.
  BODY_ENVELOPE_KEYS = %w[meta metadata header event context].freeze
  # Last, every other top-level object (data, payload, anything), but only for names that can only
  # mean the event: there a plain "type" or "kind" usually describes the resource (a card, a book).
  EVENT_ONLY_KEYS = %w[event_type eventType event_name eventName event].freeze
  MAX_BODY_TO_PARSE = 256.kilobytes

  module_function

  # Public: Works out an event's type and sender from its headers and body.
  #
  # headers - The Hash of request headers, as ingest stored them.
  # body    - The raw body String, or nil.
  # json    - The body already parsed (default: parse(body)).
  #
  # Examples
  #
  #   EventSummary.for({ "X-Github-Event" => "pull_request" }, '{"action":"opened"}')
  #   # => { event_type: "pull_request.opened", source: "GitHub" }
  #
  # Returns a Hash with :event_type (String up to 120 characters, or nil) and :source (String
  #   or nil).
  def for(headers, body, json: parse(body))
    headers = headers.to_h
    _, sender, type_header = SENDERS.find { |header, _, _| headers.key?(header) }
    sender ||= USER_AGENTS.find { |pattern, _| headers["User-Agent"].to_s.match?(pattern) }&.last
    type = headers[type_header].presence if type_header
    type ||= TYPE_BY_SHAPE[sender]&.call(json) || body_type(json)
    type = "#{type}.#{json["action"]}" if sender == "GitHub" && json.is_a?(Hash) && json["action"].is_a?(String)
    { event_type: type&.to_s&.first(120), source: sender }
  end

  # Public: Checks whether Postgres can read the body as jsonb too: an object or array, without
  # \u0000 (which jsonb rejects).
  #
  # json - The parsed body, or nil.
  # body - The raw body String.
  #
  # Returns true or false.
  def jsonb_compatible?(json, body) = (json.is_a?(Hash) || json.is_a?(Array)) && !body.to_s.include?("\\u0000")

  def parse(body)
    return if body.blank? || body.bytesize > MAX_BODY_TO_PARSE

    JSON.parse(body)
  rescue JSON::ParserError, EncodingError
    nil
  end

  def body_type(json)
    return unless json.is_a?(Hash)

    type_in(json) ||
      BODY_ENVELOPE_KEYS.lazy.filter_map { |key| type_in(json[key]) if json[key].is_a?(Hash) }.first ||
      json.each_value.lazy.filter_map { |value| type_in(value, EVENT_ONLY_KEYS) if value.is_a?(Hash) }.first
  end

  def type_in(hash, keys = BODY_TYPE_KEYS)
    keys.each do |key|
      value = hash[key]
      return value if value.is_a?(String) && value.present? && value.length <= 120
    end
    nil
  end
end
