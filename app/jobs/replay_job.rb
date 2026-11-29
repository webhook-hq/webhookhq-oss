# Sends an edited replay (Delivery with a request, see EditedRequest) to its destination or URL,
# once. The database connection is given back before the HTTP call, so a slow server doesn't hold
# one (delivery rules in CLAUDE.md).
class ReplayJob < ApplicationJob
  queue_as :replays

  def perform(delivery_id, received_at)
    delivery = Delivery.includes(:destination).find_by(id: delivery_id, received_at:)
    return unless delivery&.pending? && delivery.edited?

    request = Forwarding::Request.from_edit(delivery.request, destination: delivery.destination, delivery_id:, event_id: delivery.event_id)
    delivery.record_sent!(request.sent_record(destination_headers: delivery.destination&.headers.to_h.keys || []))
    ActiveRecord::Base.connection_handler.clear_active_connections!
    result = Forwarding::Client.deliver(request)
    delivery.record_attempt!(status: result.status, duration_ms: result.duration_ms, error: result.error, headers: result.headers, body: result.body)
    log(delivery, result)
  end

  private

  # Internal: Logs one line per replay attempt, like Forwarding::Recorder's, tagged with the
  # replay request's id.
  #
  # delivery - The Delivery replayed; its attempts_count is the count before this attempt.
  # result   - The Forwarding::Client::Result of the attempt.
  #
  # Returns true.
  def log(delivery, result)
    ok = result.success?
    line = WhqLog.line(ok ? "Replay succeeded" : "Replay failed",
                       organization_id: delivery.organization_id, endpoint_id: delivery.endpoint_id, event_id: delivery.event_id,
                       destination_id: delivery.destination_id, delivery_id: delivery.id, attempt: delivery.attempts_count + 1,
                       status: result.status, duration_ms: result.duration_ms, error: result.error_class, outcome: ok ? "ok" : "failed")
    ok ? logger.info(line) : logger.warn(line)
  end
end
