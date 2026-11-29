module Mcp
  # find_webhooks: captured webhooks on the endpoints the token can open, newest first, filtered
  # like the event list (EventQuery: type, sender, delivery state, time, text or $.JSONPath
  # search), as short summaries without headers or bodies, a page at a time.
  class FindWebhooks < Tool
    LIMIT = 20
    MAX_LIMIT = 50

    tool_name "find_webhooks"
    title "Find webhooks"
    description <<~TEXT.squish
      Finds webhooks WebhookHQ captured on the endpoints you can open, newest first. Filter by endpoint (the last part of its URL),
      event type, sender, delivery state and time, or search the text; a search starting with $ is a JSONPath condition on JSON bodies
      (like $.data.object.amount > 1000, the last 24 hours unless a range is given). Returns short summaries without headers or bodies:
      use inspect_webhook with an id to read one. Pass next_cursor back as cursor for older ones.
    TEXT
    input_schema(
      properties: {
        endpoint: { type: "string", description: "The endpoint's slug, the last part of its URL. Leave out to search every endpoint you can open." },
        type: { type: "string", description: "Event type, like invoice.paid or push." },
        sender: { type: "string", description: "Who sent it, like Stripe or GitHub; \"other\" for webhooks without a recognised sender." },
        delivery_state: { type: "string", enum: Event::DELIVERY_STATES.keys, description: "How forwarding to destinations went." },
        range: { type: "string", enum: Event::TIME_RANGES.keys, description: "Only the last hour, day, week or 30 days." },
        since: { type: "string", description: "Only webhooks received at or after this ISO 8601 time." },
        search: { type: "string", description: "Text to find in the path, headers or body, or a $.JSONPath condition on JSON bodies." },
        limit: { type: "integer", minimum: 1, maximum: MAX_LIMIT, description: "How many to return (default #{LIMIT})." },
        cursor: { type: "string", description: "next_cursor from the previous page." }
      },
      additionalProperties: false
    )
    annotations(title: "Find webhooks", read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

    class << self
      def run(scope:, call:, endpoint: nil, type: nil, sender: nil, delivery_state: nil, range: nil, since: nil, search: nil, limit: nil, cursor: nil, **)
        endpoints = scope.endpoints
        if endpoint
          found = endpoints.find_by(slug: endpoint)
          return unknown_endpoint(scope, call, endpoint) unless found

          call.ids[:endpoint_id] = found.id
          endpoints = endpoints.where(id: found.id)
        end

        query = EventQuery.new("type" => type, "source" => sender, "status" => delivery_state, "range" => range, "since" => since, "q" => search)
        return refuse(call, "invalid_time", "since must be an ISO 8601 time, like 2026-10-27T10:00:00Z.") if since.present? && !query.since

        events = query.apply(Event.where(endpoint_id: endpoints.select(:id))).reorder(received_at: :desc)
        return refuse(call, "invalid_jsonpath", "The search starts with $ but isn't a valid JSONPath expression.") if query.invalid_jsonpath?

        events = events.where(received_at: ...Time.iso8601(cursor)) if cursor.present?
        page(events, limit.to_i.nonzero? || LIMIT, jsonpath_range: query.default_range?)
      rescue ArgumentError
        refuse(call, "invalid_cursor", "cursor isn't one this tool gave: pass next_cursor exactly as returned.")
      end

      private

      def page(events, limit, jsonpath_range:)
        limit = limit.clamp(1, MAX_LIMIT)
        events = events.limit(limit + 1).to_a
        more = events.size > limit
        events = events.first(limit)
        slugs = Endpoint.where(id: events.map(&:endpoint_id).uniq).pluck(:id, :slug).to_h
        states = Delivery.summary_for(events)
        answer(**{ webhooks: events.map { |event| summary(event, endpoint: slugs[event.endpoint_id], delivery: states[event.id]) },
                   next_cursor: (events.last.received_at.iso8601(6) if more),
                   note: ("A $ search covers the last 24 hours unless you give a range." if jsonpath_range) }.compact)
      end
    end
  end
end
