module Forwarding
  # Leases up to `limit` due deliveries for sending, at most `max_in_flight` per destination at a
  # time (counting ones already leased), so one slow destination can't take every sender thread.
  # Destinations are taken in turn (one lateral lookup each), so a big backlog for one doesn't
  # starve the others. A lease runs out after LEASE: if the sender dies mid-request, the delivery
  # is sent again (with the same idempotency key). Several senders can claim side by side: the
  # outer UPDATE re-checks each row, so a delivery is only ever leased once. "Due" allows a second
  # of clock difference between the app servers (which set next_attempt_at) and the database.
  module Claim
    LEASE = 2.minutes

    # request_id is the event's: the id of the request that received the webhook.
    Job = Data.define(:delivery_id, :received_at, :retries_left, :attempt, :organization_id, :endpoint_id, :event_id, :destination_id,
                      :request_id, :request)

    module_function

    def call(limit)
      rows = lease(limit)
      return [] if rows.empty?

      jobs_for(rows)
    end

    def lease(limit)
      DeliveryQueue.connection.select_all(<<~SQL, "Forwarding Claim", [ limit, LEASE.to_i ]).to_a
        UPDATE delivery_queue SET locked_until = statement_timestamp() + make_interval(secs => $2)
        FROM (
          SELECT picked.delivery_id
          FROM (
            SELECT DISTINCT destination_id FROM delivery_queue
            WHERE next_attempt_at <= statement_timestamp() + interval '1 second' AND (locked_until IS NULL OR locked_until <= statement_timestamp())
          ) due
          JOIN destinations ON destinations.id = due.destination_id AND destinations.paused_at IS NULL
          CROSS JOIN LATERAL (
            SELECT count(*) AS n FROM delivery_queue leased
            WHERE leased.destination_id = destinations.id AND leased.locked_until > statement_timestamp()
          ) busy
          CROSS JOIN LATERAL (
            SELECT q.delivery_id, q.next_attempt_at FROM delivery_queue q
            WHERE q.destination_id = destinations.id AND q.next_attempt_at <= statement_timestamp() + interval '1 second'
              AND (q.locked_until IS NULL OR q.locked_until <= statement_timestamp())
            ORDER BY q.next_attempt_at
            LIMIT GREATEST(destinations.max_in_flight - busy.n, 0)
          ) picked
          ORDER BY picked.next_attempt_at
          LIMIT $1
        ) claimed
        WHERE delivery_queue.delivery_id = claimed.delivery_id
          AND delivery_queue.next_attempt_at IS NOT NULL
          AND (delivery_queue.locked_until IS NULL OR delivery_queue.locked_until <= statement_timestamp())
        RETURNING delivery_queue.delivery_id, delivery_queue.received_at, delivery_queue.event_id,
                  delivery_queue.destination_id, delivery_queue.retries_left
      SQL
    end

    # Public: Loads what each request needs. Events and deliveries are looked up with their
    # received_at, so Postgres only reads the partitions they're in. Deliveries whose event is gone
    # (retention, deletion) are cancelled.
    #
    # rows - The Array of leased delivery_queue row Hashes (from lease).
    #
    # Returns an Array of Jobs, one for each delivery that can still be sent.
    def jobs_for(rows)
      times = rows.map { |row| row["received_at"] }.uniq
      events = Event.where(id: rows.map { |row| row["event_id"] }, received_at: times).index_by(&:id)
      attempts = Delivery.where(id: rows.map { |row| row["delivery_id"] }, received_at: times).pluck(:id, :attempts_count).to_h
      destinations = Destination.where(id: rows.map { |row| row["destination_id"] }.uniq).index_by(&:id)

      rows.filter_map do |row|
        event, destination = events[row["event_id"]], destinations[row["destination_id"]]
        next Recorder.cancel(row["delivery_id"], row["received_at"]) unless event && destination

        attempt = attempts.fetch(row["delivery_id"], 0) + 1
        request = Request.build(event:, destination:, delivery_id: row["delivery_id"], attempt:)
        Job.new(delivery_id: row["delivery_id"], received_at: row["received_at"], retries_left: row["retries_left"], attempt:,
                organization_id: event.organization_id, endpoint_id: event.endpoint_id, event_id: event.id, destination_id: destination.id,
                request_id: event.request_id, request:)
      end
    end
  end
end
