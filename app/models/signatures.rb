# The signature debugger: checks a captured webhook's signature against the endpoint's signing
# secret and explains failures. Checked against the raw body as it arrived, and timestamps against
# when it arrived (received_at), so replays later still explain correctly.
#
#   Signatures.verify("stripe", "whsec_...", event.headers, event.body, event.received_at)
#   # => #<Result status: :valid, title: "Valid signature", ...>
module Signatures
  TOLERANCE = 5.minutes # what Stripe's, Slack's and Standard Webhooks' libraries allow

  Scheme = Data.define(:key, :name, :header, :signs, :secret_help)
  # status: :valid, :invalid, :missing (not signed) or :expired (valid but too old).
  Result = Data.define(:status, :title, :explanation, :details)

  SCHEMES = [
    Scheme.new("stripe", "Stripe", "Stripe-Signature", "the timestamp, a dot and the raw body (t.body), HMAC-SHA256, hex",
               "Each Stripe endpoint has its own secret (whsec_…), and test and live mode differ: copy it from this endpoint's page in Stripe's dashboard."),
    Scheme.new("github", "GitHub", "X-Hub-Signature-256", "the raw body, HMAC-SHA256, hex, prefixed sha256=",
               "Use the secret set on the webhook in the repository's or organization's settings."),
    Scheme.new("shopify", "Shopify", "X-Shopify-Hmac-Sha256", "the raw body, HMAC-SHA256, base64",
               "Use the app's client secret, or for webhooks made in the admin, the key shown under Settings → Notifications."),
    Scheme.new("slack", "Slack", "X-Slack-Signature", "v0:timestamp:raw body, HMAC-SHA256, hex, prefixed v0=",
               "Use the Signing Secret under Basic Information, not the verification token or a bot token."),
    Scheme.new("standard", "Standard Webhooks (Svix, Resend, Clerk…)", "Webhook-Signature", "id.timestamp.raw body, HMAC-SHA256 with the base64 part of whsec_…, base64",
               "Use the endpoint's signing secret, starting with whsec_."),
    Scheme.new("vizion", "Vizion", "X-Vizion-Signature", "the headers named in its headers= field, one per line as name: value, HMAC-SHA256, hex; " \
                                                          "the body through the SHA-256 Digest header",
               "Use the HMAC secret Vizion generated for your organization (key hmac-key-1); Vizion support can send it if you don't have it.")
  ].index_by(&:key).freeze

  module_function

  def scheme(key) = SCHEMES[key.to_s]

  # Public: Guesses the signature scheme from a webhook's headers.
  #
  # headers - The Hash of header names to values, as stored on the event.
  #
  # Examples
  #
  #   Signatures.detect("Stripe-Signature" => "t=1700000000,v1=5257a8...")
  #   # => "stripe"
  #
  # Returns the scheme's key String, or nil when no signature header is there.
  def detect(headers)
    return "standard" if header(headers, "Svix-Signature") || header(headers, "Webhook-Signature")

    SCHEMES.values.find { |scheme| header(headers, scheme.header) }&.key
  end

  def header(headers, name) = headers.to_h.find { |key, _| key.casecmp?(name) }&.last

  # Public: Checks a webhook's signature with the endpoint's scheme and secret, and explains a
  # failure.
  #
  # key         - The scheme's key String ("stripe").
  # secret      - The signing secret String.
  # headers     - The Hash of request headers, as ingest stored them.
  # body        - The raw body String.
  # received_at - The Time the webhook arrived (timestamps are checked against it).
  # sent_to     - The "post /path?query" the webhook was sent to (Event#request_target), which
  #               schemes that sign it (Vizion) need (default: nil).
  #
  # Examples
  #
  #   Signatures.verify("stripe", "whsec_...", event.headers, event.body, event.received_at)
  #   # => #<Result status: :valid, ...>
  #
  # Returns a Result.
  # Raises ArgumentError for an unknown scheme.
  def verify(key, secret, headers, body, received_at, sent_to: nil)
    scheme = scheme(key) or raise ArgumentError, "unknown signature scheme #{key}"
    parsed = key.to_s == "vizion" ? parse_vizion(headers, body.to_s.b, sent_to) : public_send(:"parse_#{key}", headers, body.to_s.b)
    return missing(scheme) unless parsed

    expected = sign(key, secret.to_s, parsed[:payload])
    details = { header: scheme.header, received: parsed[:signatures].join(" "), expected:, signs: scheme.signs }
    return invalid(scheme, key, secret.to_s, parsed, details) unless matches?(parsed[:signatures], expected)
    return digest_mismatch(details) if parsed.key?(:digest) && !digest_matches?(parsed[:digest], body.to_s.b)

    age = parsed[:timestamp] && (received_at.to_i - parsed[:timestamp]).abs
    return expired(scheme, age, details) if age && age > TOLERANCE

    Result.new(:valid, "Valid signature", "Signed with this secret over the raw body, as #{scheme.name} sends it. " \
                                          "Your app must verify the raw request body, before parsing the JSON.", details)
  end

  # Internal: Reads a Stripe signature header. The other parse_ methods do the same for their
  # scheme.
  #
  # headers - The Hash of header names to values.
  # body    - The raw body as a binary String.
  #
  # Returns a Hash with what was signed (:payload), the signatures sent (:signatures) and when
  # (:timestamp, for schemes with one), or nil when the header is missing or incomplete.
  def parse_stripe(headers, body)
    pairs = header(headers, "Stripe-Signature")&.split(",")&.map { |pair| pair.strip.split("=", 2) } or return
    timestamp = pairs.find { |key, _| key == "t" }&.last
    signatures = pairs.select { |key, _| key == "v1" }.map(&:last)
    { payload: "#{timestamp}.#{body}", signatures:, timestamp: timestamp&.to_i } if timestamp && signatures.any?
  end

  def parse_github(headers, body)
    signature = header(headers, "X-Hub-Signature-256") or return
    { payload: body, signatures: [ signature.delete_prefix("sha256=") ] }
  end

  def parse_shopify(headers, body)
    signature = header(headers, "X-Shopify-Hmac-Sha256") or return
    { payload: body, signatures: [ signature ] }
  end

  def parse_slack(headers, body)
    signature, timestamp = header(headers, "X-Slack-Signature"), header(headers, "X-Slack-Request-Timestamp")
    return unless signature && timestamp

    { payload: "v0:#{timestamp}:#{body}", signatures: [ signature.delete_prefix("v0=") ], timestamp: timestamp.to_i }
  end

  def parse_standard(headers, body)
    id = header(headers, "Webhook-Id") || header(headers, "Svix-Id")
    timestamp = header(headers, "Webhook-Timestamp") || header(headers, "Svix-Timestamp")
    signatures = (header(headers, "Webhook-Signature") || header(headers, "Svix-Signature")).to_s.split.map { |sig| sig.split(",", 2).last }
    { payload: "#{id}.#{timestamp}.#{body}", signatures:, timestamp: timestamp.to_i } if id && timestamp && signatures.any?
  end

  # Internal: Reads Vizion's signature (HTTP Signatures style): "Signature keyId=…,signature=…,
  # algorithm=SHA-256,created=<ms>,expires=<ms>,headers=(request-target) (created) host …". What's
  # signed is each named header as "name: value" on its own line; (request-target) is the method and
  # path the webhook was sent to, (created) the created field.
  #
  # Returns the Hash the other parse_ methods give, plus :digest (the Digest header), or nil.
  def parse_vizion(headers, _body, sent_to)
    raw = header(headers, "X-Vizion-Signature") or return
    fields = raw.sub(/\ASignature\s*/i, "").scan(/(\w+)=(?:"([^"]*)"|([^,]*))/).to_h { |name, quoted, plain| [ name, quoted || plain ] }
    return unless fields["signature"].present? && fields["headers"].present?

    lines = fields["headers"].split.map do |name|
      value = case name
      when "(request-target)" then sent_to
      when "(created)", "(expires)" then fields[name.delete("()")]
      else header(headers, name)
      end
      "#{name}: #{value}"
    end
    { payload: lines.join("\n"), signatures: [ fields["signature"] ], timestamp: fields["created"].presence && fields["created"].to_i / 1000,
      digest: header(headers, "Digest") }
  end

  def digest_matches?(digest, body) = digest.to_s.sub(/\ASHA-256=/i, "").casecmp?(Digest::SHA256.hexdigest(body))

  def digest_mismatch(details)
    Result.new(:invalid, "Body doesn't match its digest", "The signature matches, but the body isn't the one in the Digest header (a SHA-256 of the " \
                                                          "body): something changed it on the way, or it was re-encoded.", details)
  end

  def sign(key, secret, payload)
    case key
    when "shopify" then Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", secret, payload))
    when "standard" then Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", standard_key(secret), payload))
    else OpenSSL::HMAC.hexdigest("SHA256", secret, payload)
    end
  end

  def standard_key(secret)
    Base64.strict_decode64(secret.delete_prefix("whsec_"))
  rescue ArgumentError
    secret # not base64: compared as given, and won't match
  end

  def matches?(signatures, expected) = signatures.any? { |signature| ActiveSupport::SecurityUtils.secure_compare(signature, expected) }

  def missing(scheme)
    Result.new(:missing, "Not signed", "There's no #{scheme.header} header (or it's incomplete), so this webhook wasn't signed by " \
                                      "#{scheme.name}, or the sender isn't configured to sign.", {})
  end

  def expired(scheme, age, details)
    Result.new(:expired, "Valid, but too old", "The signature matches, but it was made #{ActiveSupport::Duration.build(age).inspect} before " \
                                               "the webhook arrived. #{scheme.name}'s libraries reject anything older than 5 minutes, to stop " \
                                               "replays. Resending an old event fails the same way: send a fresh one.", details)
  end

  # Internal: Explains a signature that doesn't match. Tries the usual mistakes with the secret
  # before falling back to "it's a different secret".
  #
  # scheme  - The Scheme checked.
  # key     - The scheme's key String.
  # secret  - The secret String given.
  # parsed  - The Hash a parse_ method returned.
  # details - The Hash of details shown with the result.
  #
  # Returns an :invalid Result.
  def invalid(scheme, key, secret, parsed, details)
    variants = { "has spaces or a line break around it: trim it" => secret.strip }
    variants["is missing its whsec_ prefix: Stripe signs with the whole secret, prefix included"] = "whsec_#{secret.strip}" if key == "stripe"
    found = variants.find { |_, candidate| candidate != secret && matches?(parsed[:signatures], sign(key, candidate, parsed[:payload])) }
    explanation = found ? "The secret #{found.first}." : "It doesn't match this secret. #{scheme.secret_help}"
    Result.new(:invalid, "Signature doesn't match", explanation, details)
  end
end
