# Events, endpoints and deliveries as JSON, for the REST API and JSON exports. Bodies are text
# when they're valid UTF-8, else base64 (body_encoding says which).
module EventJson
  module_function

  def summary(event)
    { id: event.id, endpoint_id: event.endpoint_id, received_at: event.received_at.iso8601(6), method: event.http_method,
      path: "/#{event.path}", query: event.query_string.presence, content_type: event.content_type, size: event.body_size,
      event_type: event.event_type, source: event.source }
  end

  def full(event, deliveries: [])
    text = event.body_text
    summary(event).merge(
      headers: event.headers, body: text || (event.body && Base64.strict_encode64(event.body)),
      body_encoding: text || event.body.nil? ? "text" : "base64", source_ip: event.source_ip&.to_s,
      deliveries: deliveries.map { |delivery| delivery(delivery) }
    )
  end

  def delivery(delivery)
    { id: delivery.id, destination_id: delivery.destination_id, state: delivery.state, attempts: delivery.attempts_count,
      last_status: delivery.last_status, next_attempt_at: delivery.next_attempt_at&.iso8601, completed_at: delivery.completed_at&.iso8601 }
  end

  def endpoint(endpoint)
    { id: endpoint.id, name: endpoint.name, slug: endpoint.slug, url: endpoint.url, workspace: endpoint.workspace&.slug,
      protected: endpoint.protected?, created_at: endpoint.created_at.iso8601 }
  end
end
