# Sends an EditedRequest for an event to a destination, a URL or a tunnel, recorded as a
# Delivery with the request on it (edit and replay, signed test events). Destinations and URLs
# go through ReplayJob; tunnels get it straight away.
module Replay
  module_function

  def send!(event:, edit:, destination: nil, tunnel: nil)
    request = edit.to_stored(event)
    return TunnelDelivery.send_event(tunnel, event, request:) if edit.target == "tunnel"

    delivery = Delivery.create!(id: SecureRandom.uuid, received_at: event.received_at, event_id: event.id, destination:, endpoint_id: event.endpoint_id,
                                workspace_id: event.workspace_id, organization_id: event.organization_id, request:)
    ReplayJob.perform_later(delivery.id, delivery.received_at.iso8601(6))
  end
end
