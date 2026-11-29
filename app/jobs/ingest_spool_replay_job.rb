# Moves webhooks kept while Postgres was unavailable (IngestFallback's spool) into the events
# table. Each keeps the request id of the ingest request that kept it. One already stored (the
# run that stored it couldn't delete it) counts as done, so it's deleted rather than stored
# twice.
class IngestSpoolReplayJob < ApplicationJob
  queue_as :events

  def perform
    stored = duplicates = 0
    IngestFallback.replay do |attributes|
      Ingest::Receiver.store_kept(attributes) ? stored += 1 : duplicates += 1
    end
    return unless (stored + duplicates).positive?

    logger.info(WhqLog.line("Stored spooled webhooks", count: stored, duplicates: duplicates.nonzero?))
  end
end
