module Mcp
  # wait_for_webhook: waits, within the one request, for the next webhook on an endpoint (of one
  # type, if given) for up to MAX_WAIT, and returns its summary. Only webhooks EventProcessor has
  # processed count, so its type is known. Mcp::Arrivals does the waiting
  # (one database check a second for all of a process's waits, how many may wait at once); nothing
  # is kept between requests.
  class WaitForWebhook < Tool
    # Proxies commonly give up on a response after 30 seconds, and a deploy drains requests for
    # about as long: a wait ends well before either, so the agent gets its answer and no thread
    # keeps waiting for a client that's gone.
    DEFAULT_WAIT = 20
    MAX_WAIT = 25

    tool_name "wait_for_webhook"
    title "Wait for a webhook"
    description <<~TEXT.squish
      Waits for the next webhook to arrive on an endpoint (optionally of one event type) and returns its summary, for "I'm sending a
      test now, tell me when it lands". Waits up to #{MAX_WAIT} seconds (default #{DEFAULT_WAIT}); if nothing came, call it again.
      Use inspect_webhook with the id to read it.
    TEXT
    input_schema(
      properties: {
        endpoint: { type: "string", description: "The endpoint's slug, the last part of its URL." },
        type: { type: "string", description: "Only a webhook of this event type, like invoice.paid." },
        since: { type: "string", description: "Count webhooks received at or after this ISO 8601 time instead of from now (to not miss one sent just before)." },
        timeout_seconds: { type: "integer", minimum: 1, maximum: MAX_WAIT, description: "How long to wait (default #{DEFAULT_WAIT})." }
      },
      required: [ "endpoint" ], additionalProperties: false
    )
    annotations(title: "Wait for a webhook", read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

    class << self
      def run(scope:, call:, server_context:, endpoint:, type: nil, since: nil, timeout_seconds: nil, **)
        found = scope.endpoints.find_by(slug: endpoint)
        return unknown_endpoint(scope, call, endpoint) unless found

        call.ids[:endpoint_id] = found.id
        from = since.present? ? Time.iso8601(since) : Time.current
        deadline = Arrivals.monotonic + (timeout_seconds || DEFAULT_WAIT).to_i.clamp(1, MAX_WAIT)
        arrival = Arrivals.wait(endpoint_id: found.id, from:, type:, deadline:, cancelled: -> { server_context.cancelled? })
        event = arrival.event
        unless event
          return answer(arrived: false, message: "Nothing arrived on #{found.slug} yet. Call wait_for_webhook again to keep waiting.") if arrival.waited

          call.reason = "busy"
          return answer(arrived: false, message: "Nothing has arrived on #{found.slug}, and the server is busy with other waits, so it didn't wait. " \
                                                 "Call wait_for_webhook again in a few seconds, with since #{from.iso8601} so nothing is missed.")
        end

        call.ids[:event_id] = event.id
        answer(arrived: true, webhook: summary(event, endpoint: found.slug, delivery: Delivery.summary_for([ event ])[event.id]))
      rescue ArgumentError
        refuse(call, "invalid_time", "since must be an ISO 8601 time, like 2026-10-27T10:00:00Z.")
      end
    end
  end
end
