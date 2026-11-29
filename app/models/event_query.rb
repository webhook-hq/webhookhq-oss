# The event list's filters, shared by the endpoint page, exports and the API: type, sender,
# delivery state, time range, since (a time) and search. A search starting with "$" is JSONPath,
# which reads bodies, so it's limited to a time range (the last 24 hours unless one is chosen).
#
#   query = EventQuery.new(params.permit(*EventQuery::FILTERS))
#   events = query.apply(endpoint.events)
#   query.invalid_jsonpath? # the search looked like JSONPath but didn't parse
class EventQuery
  FILTERS = %w[q type source status range since].freeze
  JSONPATH_DEFAULT_RANGE = "24h"
  # source=other: webhooks without a recognised sender (EventSummary found none).
  OTHER_SOURCE = "other"

  attr_reader :filters

  def initialize(params)
    @filters = params.to_h.stringify_keys.slice(*FILTERS).transform_values(&:to_s).compact_blank
    @chosen_range = @filters["range"]
    @filters["range"] ||= JSONPATH_DEFAULT_RANGE if jsonpath?
  end

  def jsonpath? = Event.jsonpath?(filters["q"])
  # Public: Tells whether the range wasn't chosen but is the 24 hours a body search is limited to.
  #
  # Returns true or false.
  def default_range? = @chosen_range.nil? && filters.key?("range")
  def invalid_jsonpath? = @invalid_jsonpath || false
  def any? = filters.any?

  def apply(scope)
    scope = scope.where(event_type: filters["type"]) if filters["type"]
    scope = scope.where(source: filters["source"] == OTHER_SOURCE ? nil : filters["source"]) if filters["source"]
    scope = scope.where(received_at: since..) if since
    scope = scope.delivery_state(filters["status"]).received_within(filters["range"])
    return scope.search(filters["q"]) unless jsonpath?

    matching(scope, filters["q"].strip)
  end

  def since
    Time.iso8601(filters["since"]) if filters["since"]
  rescue ArgumentError
    nil
  end

  private

  def matching(scope, path)
    valid = Event.jsonpath?(path) && Event.valid_jsonpath?(path)
    @invalid_jsonpath ||= !valid
    valid ? scope.matching_jsonpath(path) : scope.none
  end
end
