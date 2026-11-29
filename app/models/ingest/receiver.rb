module Ingest
  # Stores a webhook: a single insert. EventProcessor picks it up from there (processed_at is
  # NULL). Used by the ingest controller and the replay of kept webhooks.
  module Receiver
    module_function

    def store(attributes)
      # The SQL log would show the inserted headers and body.
      silence_sql { Event.insert!(attributes) }
    end

    # Public: Stores a webhook IngestFallback kept, unless it's already stored (a replay that
    # stored it couldn't delete it from the spool).
    #
    # attributes - The Hash of event attributes, with the event's id and received_at.
    #
    # Returns true if it was stored now, false if it already was.
    def store_kept(attributes)
      silence_sql { Event.insert(attributes, unique_by: %i[id received_at], returning: :id).rows.any? }
    end

    def silence_sql(&)
      logger = ActiveRecord::Base.logger
      logger ? logger.silence(&) : yield
    end
  end
end
