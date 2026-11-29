# Says at boot, at error level, when the ingest spool can't be written (IngestFallback): webhooks
# that can't go to Postgres would then be lost. In production the spool is a named
# Docker volume (ingest-spool in compose.yaml), which the image seeds owned by the app user;
# a bind mount of a host directory owned by root would fail this check.
Rails.application.config.after_initialize do
  next unless Rails.env.production?
  next if IngestFallback.spool_writable?

  Rails.logger.error(WhqLog.line("Ingest spool not writable, webhooks Postgres can't take will be lost",
                                 directory: IngestFallback.directory, outcome: "failed"))
end
