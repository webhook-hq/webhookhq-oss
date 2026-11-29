# Work after a webhook is stored: what it is (EventSummary), its deliveries to the endpoint's
# destinations (Forwarding::Enqueue) and CLI tunnels (TunnelDelivery), and live updates. The
# events table is its own queue: ingest only inserts, with processed_at NULL, and bin/events
# claims unprocessed events in batches (FOR UPDATE SKIP LOCKED, so several processors can run
# side by side). A batch costs one select and one update, instead of a job per webhook. A stored
# event is always processed: the update and its deliveries commit together, so nothing is done
# twice or skipped.
module EventProcessor
  BATCH_SIZE = 250
  IDLE_WAIT = 0.1 # seconds between polls when there's nothing to do
  ERROR_WAIT = 1

  module_function

  # Public: Processes events in batches until `stop` returns true (bin/events stops on TERM or
  # INT). Database errors are logged without their message and retried after ERROR_WAIT.
  #
  # stop - The Proc checked before each batch (default: never stops).
  #
  # Returns nothing.
  def run(stop: -> { false })
    until stop.call
      begin
        # The reloader picks up code changes between batches in development; ::EventProcessor is
        # looked up each time, since this running copy may be the old one.
        # Each batch is work no request started: it gets its own request id (WhqLog.work), which
        # the jobs it enqueues carry; each event keeps its ingest request's id (Event#request_id).
        processed = WhqLog.work { Rails.application.reloader.wrap { ::EventProcessor.process_batch } }
        sleep(IDLE_WAIT) if processed < BATCH_SIZE
      rescue ActiveRecord::ActiveRecordError, PG::Error => e
        # Not the message: it could quote event data.
        Rails.logger.error(WhqLog.line("Event processing failed, retrying in a second", error: e.class.name, outcome: "retrying"))
        sleep(ERROR_WAIT)
      end
    end
  end

  # Public: Processes up to BATCH_SIZE events, oldest first, in one transaction; tunnels and
  # live updates are told after it commits.
  #
  # Returns the Integer number of events processed.
  def process_batch
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    tunnel_messages = []
    events = Event.transaction do
      claim.tap do |claimed|
        next if claimed.empty?

        summarize(claimed)
        Forwarding::Enqueue.call(claimed)
        tunnel_messages = TunnelDelivery.enqueue(claimed)
      end
    end
    # After commit: CLI tunnels get their webhooks and open pages refresh with the summaries.
    TunnelDelivery.broadcast(tunnel_messages)
    events.map(&:endpoint_id).uniq.each { |endpoint_id| RefreshEndpointJob.schedule(endpoint_id) }
    log_batch(events, started)
    events.size
  end

  # Public: Logs one line per batch, not per event (CLAUDE.md, Logging).
  #
  # events - The Array of processed Events.
  # started - The Float monotonic clock reading when the batch began.
  #
  # Returns nothing.
  def log_batch(events, started)
    return if events.empty?

    Rails.logger.info(WhqLog.line("Processed events", count: events.size,
                                                      duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round))
  end

  # Public: Locks the next unprocessed events, skipping ones another processor holds. Bodies
  # over EventSummary's limit aren't parsed, so they aren't loaded either. Call it inside a
  # transaction.
  #
  # Returns an Array of up to BATCH_SIZE Events, oldest first.
  def claim
    Event.find_by_sql(<<~SQL)
      SELECT id, received_at, organization_id, workspace_id, endpoint_id, http_method, path, query_string, headers, body_size,
             event_type, source,
             CASE WHEN body_size <= #{EventSummary::MAX_BODY_TO_PARSE} THEN body END AS body
      FROM events WHERE processed_at IS NULL
      ORDER BY received_at LIMIT #{BATCH_SIZE}
      FOR UPDATE SKIP LOCKED
    SQL
  end

  # Public: Stores each event's type, sender and json_body and marks it processed, in one UPDATE for the batch with the values passed as arrays.
  #
  # events - The Array of claimed Events; their event_type and source are set too.
  #
  # Returns the Integer number of rows updated.
  def summarize(events)
    summaries = events.map do |event|
      json = EventSummary.parse(event.body)
      EventSummary.for(event.headers, event.body, json:).merge(json_body: EventSummary.jsonb_compatible?(json, event.body)).tap do |summary|
        event.assign_attributes(summary.slice(:event_type, :source)) # for the tunnels that get it next
      end
    end
    connection.exec_update(<<~SQL, "EventProcessor Summarize", [
      UPDATE events SET event_type = v.event_type, source = v.source, json_body = v.json_body, processed_at = now()
      FROM unnest($1::uuid[], $2::timestamp[], $3::text[], $4::text[], $5::boolean[])
        AS v (id, received_at, event_type, source, json_body)
      WHERE events.id = v.id AND events.received_at = v.received_at
    SQL
      array(events.map(&:id)), array(events.map { |event| event.received_at.utc.strftime("%F %T.%6N") }),
      array(summaries.pluck(:event_type)), array(summaries.pluck(:source)), array(summaries.pluck(:json_body))
    ])
  end

  def array(values) = PG::TextEncoder::Array.new.encode(values)

  def connection = Event.connection
end
