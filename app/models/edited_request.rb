# A captured webhook as edited before sending it again (edit and replay): method, path, query,
# headers and body, and where to: one of the endpoint's destinations, a public URL, or the
# member's own open tunnel. Stored on the Delivery it creates (request), so the event's history shows
# exactly what was sent. Binary bodies can't be edited and are sent unchanged.
class EditedRequest
  include ActiveModel::Model
  include HeaderPairs

  METHODS = %w[POST PUT PATCH DELETE GET].freeze
  TARGETS = %w[destination url tunnel].freeze
  MAX_BODY = 2.megabytes

  attr_accessor :http_method, :path, :query, :body, :target, :destination_id, :url, :binary_body
  attr_writer :headers

  header_pairs_for :headers, reserved: %w[host content-length transfer-encoding connection keep-alive te upgrade trailer],
                             reserved_prefixes: %w[x-webhookhq-], reason: "it's set when sending"

  validates :http_method, inclusion: { in: METHODS, message: "must be one of #{METHODS.join(", ")}" }
  validates :target, inclusion: { in: TARGETS, message: "is needed: pick where to send it" }
  validates :path, format: { with: %r{\A[^\s?#]*\z}, message: "can't contain spaces, ? or #" }
  validates :body, length: { maximum: MAX_BODY }
  validate :url_usable, if: -> { target == "url" }

  def self.from(event)
    new(http_method: event.http_method, path: event.path, query: event.query_string, body: event.body_text.to_s,
        headers: event.headers.reject { |name, value| Forwarding::Request.skip?(name, value) }, binary_body: event.body_text.nil? && event.body.present?)
  end

  def headers = @headers || {}

  # Public: Builds what's stored on the Delivery (request): the body as base64, so any bytes
  # survive.
  #
  # event - The Event being replayed; its body is sent unchanged when it's binary.
  #
  # Returns a Hash with :method, :path, :query, :headers and :body, and :url for a public URL.
  def to_stored(event)
    sent_body = binary_body ? event.body.to_s : body.to_s
    { method: http_method, path: path.to_s.delete_prefix("/"), query: query.to_s.delete_prefix("?"), headers:,
      body: Base64.strict_encode64(sent_body), url: (url.strip if target == "url") }.compact
  end

  private

  def url_usable
    parsed = URI.parse(url.to_s.strip)
    return errors.add(:url, "must be a full URL starting with https:// or http://") unless parsed.is_a?(URI::HTTP) && parsed.host.present?

    problem = Forwarding::Address.problem_with(parsed.host)
    errors.add(:url, "#{problem}: send to public servers, or to your machine through whq listen") if problem
  rescue URI::InvalidURIError
    errors.add(:url, "isn't a valid URL")
  end
end
