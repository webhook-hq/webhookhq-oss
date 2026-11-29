# Jobs carry the request id that enqueued them and log under it (WhqLog::JobRequestId).
ActiveSupport.on_load(:active_job) { prepend WhqLog::JobRequestId }
