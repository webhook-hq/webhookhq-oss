# Sending webhooks to CLI tunnels (Tunnel). EventProcessor calls enqueue in its batch
# transaction (a pending Delivery per open tunnel on the event's endpoint) and broadcast after
# it commits. The CLI sends each one to the local app and reports back through TunnelChannel
# (record_result). There are no retries: replay an event to send it again.
module TunnelDelivery
  Message = Data.define(:tunnel, :delivery_id, :event)

  module_function

  def enqueue(events)
    tunnels = authorized(Tunnel.open.where(endpoint_id: events.map(&:endpoint_id).uniq)).group_by(&:endpoint_id)
    return [] if tunnels.empty?

    messages = events.flat_map do |event|
      tunnels.fetch(event.endpoint_id, []).map { |tunnel| Message.new(tunnel:, delivery_id: SecureRandom.uuid, event:) }
    end
    insert(messages)
    messages
  end

  # Internal: Keeps the tunnels whose token may still see their endpoint, and closes the rest, so
  # no webhook reaches someone who has lost access between heartbeats. Open tunnels are few (one
  # per running `whq listen`), so the check costs a couple of queries per tunnel per batch.
  #
  # tunnels - The Tunnels (a relation or Array) to check.
  #
  # Returns an Array of authorized Tunnels.
  def authorized(tunnels)
    tunnels.select do |tunnel|
      next true if tunnel.authorized?

      tunnel.disconnect!
      false
    end
  end

  # Public: Sends one event to one tunnel now (replays from the dashboard).
  #
  # tunnel  - The open Tunnel to send it to.
  # event   - The Event to send.
  # request - The edited request Hash (EditedRequest#to_stored) to send instead of the event's
  #           own, or nil (default: nil).
  #
  # Returns nothing.
  def send_event(tunnel, event, request: nil)
    message = Message.new(tunnel:, delivery_id: SecureRandom.uuid, event:)
    insert([ message ], request:)
    broadcast([ message ], request:)
  end

  def insert(messages, request: nil)
    return if messages.empty?

    Delivery.insert_all!(messages.map do |message|
      event = message.event
      { id: message.delivery_id, received_at: event.received_at, event_id: event.id, tunnel_id: message.tunnel.id,
        endpoint_id: event.endpoint_id, workspace_id: event.workspace_id, organization_id: event.organization_id, request: }
    end)
  end

  # Public: Sends messages to their tunnels over Action Cable. Bodies go base64-encoded, so
  # binary payloads arrive intact.
  #
  # messages - The Array of Messages (from enqueue).
  # request  - The edited request Hash to send instead of the event's own, or nil (default: nil).
  #
  # Returns nothing.
  def broadcast(messages, request: nil)
    messages.each do |message|
      event = payload(message.event)
      event.merge!(request.slice(:method, :path, :query, :headers, :body)) if request
      ActionCable.server.broadcast(message.tunnel.stream, { type: "event", delivery_id: message.delivery_id, event: })
    end
  end

  def payload(event)
    { id: event.id, short_id: event.short_id, event_type: event.event_type, received_at: event.received_at.iso8601(6),
      method: event.http_method, path: event.path, query: event.query_string,
      headers: event.headers.reject { |name, value| Forwarding::Request.skip?(name, value) },
      body: (body = full_body(event)) && Base64.strict_encode64(body) }
  end

  # Internal: Reads the event's whole body. EventProcessor doesn't load bodies over
  # EventSummary's limit; tunnels get them whole.
  #
  # event - The Event, possibly loaded without its body.
  #
  # Returns the body String, or nil when the event has none.
  def full_body(event)
    return event.body unless event.has_attribute?(:body_size) && event.body.nil? && event.body_size.positive?

    Event.where(id: event.id, received_at: event.received_at).pick(:body)
  end

  # Public: Records what the local app answered (or why it couldn't be reached), as the CLI
  # reports it. Ignores deliveries that aren't this tunnel's or aren't pending any more.
  #
  # tunnel - The Tunnel reporting.
  # data   - The Hash the CLI sent: "delivery_id", "status", "duration_ms", "error", "headers"
  #          and "body".
  #
  # Returns nothing.
  def record_result(tunnel, data)
    delivery = Delivery.where(tunnel_id: tunnel.id, state: "pending").find_by(id: data["delivery_id"]) or return
    delivery.record_attempt!(status: data["status"].to_i.nonzero?, duration_ms: data["duration_ms"].to_i, error: data["error"].presence,
                             headers: data["headers"].to_h, body: data["body"])
  end
end
