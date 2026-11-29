# One event's delivery to one destination, with every attempt (status, timing, the response's
# headers and first 16 KB of body). Lives in the day-partitioned deliveries table next to its
# event (primary key id + received_at). Pending deliveries also have a DeliveryQueue row, which
# is what the sender works from. Never log attempts: responses can contain customer data.
class Delivery < ApplicationRecord
  self.primary_key = :id

  STATES = %w[pending succeeded failed cancelled].freeze

  belongs_to :destination, optional: true # may have been deleted since; nil for tunnel deliveries
  belongs_to :tunnel, optional: true

  # Public: Names where it went: the destination's or tunnel's name, or the URL an edited
  # replay went to.
  #
  # Returns a String ("Removed destination" when the destination is gone).
  def target_label = destination&.label || tunnel&.label || request&.dig("url") || "Removed destination"

  def edited? = request.present?

  # Public: Stores one try's outcome and settles the delivery: succeeded for a 2xx status, else
  # failed. Tunnels and replays try once; destination retries go through Forwarding::Recorder.
  #
  # status      - The Integer HTTP status, or nil when no response came.
  # duration_ms - The Integer time the try took, in milliseconds.
  # error       - The String error, cut to 300 characters (default: nil).
  # headers     - The Hash of response headers, first 50 kept (default: {}).
  # body        - The String response body, first Forwarding::Client::BODY_LIMIT bytes kept
  #               (default: nil).
  #
  # Returns nothing.
  def record_attempt!(status:, duration_ms:, error: nil, headers: {}, body: nil)
    attempt = { at: Time.current.iso8601(3), number: attempts_count + 1, status:, duration_ms:, error: error&.first(300),
                headers: headers.to_h.first(50).to_h, body: body && Forwarding::Client.text(body.to_s.byteslice(0, Forwarding::Client::BODY_LIMIT).dup),
                request_id: Current.request_id }.compact
    Delivery.where(id:, received_at:).update_all( # rubocop:disable Rails/SkipsModelValidations
      [ "attempts = attempts || ?::jsonb, attempts_count = attempts_count + 1, last_status = ?, state = ?, completed_at = ?, updated_at = ?",
        [ attempt ].to_json, status, status.to_i.between?(200, 299) ? "succeeded" : "failed", Time.current, Time.current ]
    )
    RefreshEndpointJob.schedule(endpoint_id)
  end

  # Public: Adds what an edited replay is about to send to its stored edit (request["sent"]),
  # so the event page shows what went out even after the destination changes.
  #
  # sent - The Hash from Forwarding::Request#sent_record (masked URL and header names).
  #
  # Returns nothing.
  def record_sent!(sent)
    self.request = request.merge("sent" => sent)
    Delivery.where(id:, received_at:).update_all(request:, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  def self.for_event(event) = where(event_id: event.id, received_at: event.received_at)

  # Public: Sums up the deliveries of a page of events: failed if any delivery failed, pending
  # if any is still pending, else succeeded (or cancelled).
  #
  # events - The Array of Events on the page.
  #
  # Examples
  #
  #   Delivery.summary_for(events)
  #   # => { "0193..." => "failed", "0194..." => "succeeded" }
  #
  # Returns a Hash of event id String => state String; events without deliveries are left out.
  def self.summary_for(events)
    return {} if events.empty?

    where(event_id: events.map(&:id), received_at: events.map(&:received_at).uniq)
      .group(:event_id).pluck(:event_id, Arel.sql("array_agg(DISTINCT state)"))
      .to_h { |event_id, states| [ event_id, STATES_BY_PRIORITY.find { |state| states.include?(state) } ] }
  end
  STATES_BY_PRIORITY = %w[failed pending succeeded cancelled].freeze

  STATES.each { |state| define_method(:"#{state}?") { self.state == state } }

  def latest_attempt = attempts.last
end
