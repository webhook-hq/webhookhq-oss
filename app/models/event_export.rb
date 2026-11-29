require "csv"

# An endpoint's events, newest first, as CSV or JSON, streamed in batches so a large export
# never sits in memory. Capped at LIMIT events; narrow it with the event list's filters.
class EventExport
  LIMIT = 50_000
  BATCH_SIZE = 500
  CSV_COLUMNS = %w[id received_at method path query content_type size event_type source body].freeze

  def initialize(scope) = @scope = scope

  def csv
    Enumerator.new do |out|
      out << CSV.generate_line(CSV_COLUMNS)
      each_event do |event|
        row = EventJson.summary(event).values_at(:id, :received_at, :method, :path, :query, :content_type, :size, :event_type, :source)
        out << CSV.generate_line(row << event.body_text)
      end
    end
  end

  def json
    Enumerator.new do |out|
      out << "["
      first = true
      each_event do |event|
        out << (first ? "\n" : ",\n") << EventJson.full(event).except(:deliveries).to_json
        first = false
      end
      out << "\n]\n"
    end
  end

  private

  # Walks back from the newest event, a batch at a time, by (received_at, id) so events sharing
  # a timestamp are neither skipped nor repeated.
  def each_event(&)
    cursor, sent = nil, 0
    while sent < LIMIT
      batch = @scope.reorder(received_at: :desc, id: :desc).limit([ BATCH_SIZE, LIMIT - sent ].min)
      batch = batch.where("(events.received_at, events.id) < (?, ?)", *cursor) if cursor
      events = batch.to_a
      break if events.empty?

      events.each(&)
      sent += events.size
      cursor = [ events.last.received_at, events.last.id ]
    end
  end
end
