# Events of an endpoint the token can see.
#   GET /api/v1/events?endpoint=<slug>[&type=&source=&status=&range=&since=&q=][&before=][&limit=]
#     newest first, without bodies; page back with next_before
#   GET /api/v1/events/:id   one event in full, with its deliveries
module Api
  module V1
    class EventsController < BaseController
      MAX_LIMIT = 100

      def index
        endpoint = accessible_endpoints.find_by!(slug: params.require(:endpoint))
        query = EventQuery.new(params.permit(*EventQuery::FILTERS))
        scope = query.apply(endpoint.events)
        return render_error(:bad_request, "invalid_jsonpath", "q isn't a valid JSONPath expression.") if query.invalid_jsonpath?

        scope = scope.where(received_at: ...Time.iso8601(params[:before])) if params[:before].present?
        limit = params.fetch(:limit, 50).to_i.clamp(1, MAX_LIMIT)
        events = scope.limit(limit + 1).to_a
        more = events.size > limit
        events = events.first(limit)
        render json: { events: events.map { |event| EventJson.summary(event) }, has_more: more,
                       next_before: (events.last.received_at.iso8601(6) if more) }
      rescue ArgumentError
        render_error(:bad_request, "invalid_time", "before and since must be ISO 8601 times, like 2026-10-27T10:00:00Z.")
      end

      def show
        event = token_scope.find_event(params[:id])
        render json: { event: EventJson.full(event, deliveries: Delivery.for_event(event).order(:created_at)) }
      end

      rescue_from AccessTokenScope::AmbiguousId do
        render_error(:conflict, "ambiguous_id", "More than one event starts with #{params[:id]}: use more characters, or the full id.")
      end
    end
  end
end
