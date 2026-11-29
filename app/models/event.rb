# A received webhook, stored exactly as it arrived. Lives in the day-partitioned events table
# (primary key id + received_at); rows are only written by ingest and removed by retention.
# Never log its body, headers or query string.
class Event < ApplicationRecord
  self.primary_key = :id

  belongs_to :endpoint
  belongs_to :organization

  scope :recent, -> { order(received_at: :desc) }

  SHORT_ID_LENGTH = 7

  # Events matching what someone typed: a short or full id prefix, the event type or path
  # (case-insensitive), or exact text in the body. Bodies are bytes, so body matches are exact.
  scope :search, lambda { |query|
    query = query.to_s.strip
    next all if query.empty?

    like = "%#{sanitize_sql_like(query)}%"
    id_prefix = "#{sanitize_sql_like(query.downcase.delete("-"))}%"
    where("replace(events.id::text, '-', '') LIKE :id_prefix OR events.event_type ILIKE :like OR events.path ILIKE :like " \
          "OR position(convert_to(:query, 'UTF8') in events.body) > 0", id_prefix:, like:, query:)
  }

  TIME_RANGES = { "1h" => 1.hour, "24h" => 24.hours, "7d" => 7.days, "30d" => 30.days }.freeze

  scope :received_within, ->(range) { TIME_RANGES[range] ? where(received_at: TIME_RANGES[range].ago..) : all }

  # Events whose deliveries ended up in a state: "failed" (any failed), "pending" (any still
  # being sent) or "delivered" (all succeeded). Deliveries share the event's received_at.
  DELIVERY_STATES = {
    "failed" => "EXISTS (SELECT 1 FROM deliveries d WHERE d.event_id = events.id AND d.received_at = events.received_at AND d.state = 'failed')",
    "pending" => "EXISTS (SELECT 1 FROM deliveries d WHERE d.event_id = events.id AND d.received_at = events.received_at AND d.state = 'pending')",
    "delivered" => "EXISTS (SELECT 1 FROM deliveries d WHERE d.event_id = events.id AND d.received_at = events.received_at AND d.state = 'succeeded') " \
                   "AND NOT EXISTS (SELECT 1 FROM deliveries d WHERE d.event_id = events.id AND d.received_at = events.received_at " \
                   "AND d.state IN ('failed', 'pending'))"
  }.freeze

  scope :delivery_state, ->(state) { DELIVERY_STATES[state] ? where(DELIVERY_STATES[state]) : all }

  # Events whose JSON body matches a JSONPath: a path ("$.data.object.customer") matches when it
  # finds a value other than false or null, a predicate ("$.data.object.amount > 1000") when it's
  # true. Only bodies parsed as JSON are read (json_body); the CASE keeps Postgres from casting
  # any other body. Check the expression with valid_jsonpath? first: invalid ones raise.
  scope :matching_jsonpath, lambda { |path|
    where("jsonb_path_query_first(CASE WHEN events.json_body THEN convert_from(events.body, 'UTF8')::jsonb END, ?::jsonpath, '{}', true) " \
          "NOT IN ('false'::jsonb, 'null'::jsonb)", path)
  }

  def self.jsonpath?(query) = query.to_s.strip.start_with?("$")

  def self.valid_jsonpath?(path)
    connection.select_value(sanitize_sql_array([ "SELECT pg_input_is_valid(?, 'jsonpath')", path.to_s ]))
  end

  # Public: Lists the event types or senders among an endpoint's recent events, for filter
  # menus. Looks at the latest `sample` events only, so it stays quick on busy endpoints.
  #
  # endpoint_id - The endpoint's id String.
  # column      - The column to list, :event_type or :source (Symbol or String).
  # sample      - The Integer number of latest events to look at (default: 5_000).
  #
  # Examples
  #
  #   Event.recent_values(endpoint.id, :source)
  #   # => ["GitHub", "Stripe"]
  #
  # Returns a sorted Array of up to 200 distinct value Strings.
  # Raises ArgumentError if the column isn't event_type or source.
  def self.recent_values(endpoint_id, column, sample: 5_000)
    raise ArgumentError, "can't list #{column}" unless %w[event_type source].include?(column.to_s)

    recent = where(endpoint_id:).order(received_at: :desc).limit(sample).select(column)
    from(recent, :events).where.not(column => nil).distinct.order(column).limit(200).pluck(column)
  end

  # Public: Shortens the id like a commit hash: enough to tell events apart and to search for;
  # the full id is shown in the event's detail.
  #
  # Examples
  #
  #   event.short_id
  #   # => "0193a7f"
  #
  # Returns the first SHORT_ID_LENGTH hex characters of the id as a String.
  def short_id = id.to_s.delete("-").first(SHORT_ID_LENGTH)

  # Public: Gives the method and path the webhook was sent to, as HTTP Signatures name it
  # ("(request-target)"): the endpoint's ingest path, the extra path and the query string.
  #
  # Examples
  #
  #   event.request_target
  #   # => "post /acme/vizion-prod/updates?v=2"
  #
  # Returns a String.
  def request_target
    "#{http_method.to_s.downcase} #{URI(endpoint.url).path}#{"/#{path}" if path.present?}#{"?#{query_string}" if query_string.present?}"
  end

  def json?
    content_type.to_s.match?(%r{\bjson\b}i) || body.to_s.lstrip.start_with?("{", "[")
  end

  # Public: Reads the body as text for display.
  #
  # Returns the body String in UTF-8, or nil if it isn't valid UTF-8 (binary payloads).
  def body_text
    text = body.to_s.dup.force_encoding(Encoding::UTF_8)
    text.valid_encoding? ? text : nil
  end

  def pretty_body
    return body_text unless json?

    JSON.pretty_generate(JSON.parse(body_text.to_s))
  rescue JSON::ParserError
    body_text
  end

  # Public: Reads an XML body for the event page's Pretty and Tree views (XmlBody): by its
  # content type (application/xml, text/xml, +xml), or one without a content type that starts
  # with `<?xml`.
  #
  # Returns an XmlBody (check #readable?), or nil when the body isn't XML.
  def xml_body
    return @xml_body if defined?(@xml_body)

    text = body_text
    @xml_body = (XmlBody.new(text) if text.present? && !json? && XmlBody.xml?(content_type, text))
  end

  # Public: Reads a form body's fields for the event page's Form tab (FormFields).
  #
  # Returns a FormFields, or nil when the body isn't form data.
  def form_fields
    return @form_fields if defined?(@form_fields)

    @form_fields = FormFields.parse(body, content_type)
  end
end
