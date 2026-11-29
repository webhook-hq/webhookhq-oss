module Forwarding
  # Stores what happened to sent deliveries, a batch at a time: the attempt goes on the delivery,
  # then it succeeded, is scheduled again (Schedule) or has failed for good. Destinations track
  # consecutive failures and are paused after failing for an hour (Destination::PAUSE_AFTER).
  module Recorder
    module_function

    # Public: Records a batch of attempts in one transaction, then schedules live updates for
    # their endpoints.
    #
    # results - The Array of [Claim::Job, Client::Result] pairs.
    #
    # Returns nothing.
    def record(results)
      now = Time.current
      lines = ActiveRecord::Base.transaction do
        results.map { |job, result| record_one(job, result, now) }.tap { update_destinations(results, now) }
      end
      lines.each { |level, line| Rails.logger.public_send(level, line) } # once committed
      results.map { |job, _| job.endpoint_id }.uniq.each { |endpoint_id| RefreshEndpointJob.schedule(endpoint_id) }
    end

    # Public: Records one attempt: finishes the delivery, or schedules its retry.
    #
    # job    - The Forwarding::Claim::Job attempted.
    # result - The Forwarding::Client::Result of the attempt.
    # now    - The Time the batch is recorded at.
    #
    # Returns the Array [level Symbol, line String] to log once the batch commits.
    def record_one(job, result, now)
      queue = DeliveryQueue.where(delivery_id: job.delivery_id)
      if result.success?
        finish(job, result, now, "succeeded")
        [ :info, attempt_line("Delivery succeeded", job, result, outcome: "ok") ]
      elsif job.retries_left.positive?
        next_at = now + Schedule.delay(job.retries_left, retry_after: result.retry_after)
        update_delivery(job, result, now, state: "pending", next_attempt_at: next_at)
        queue.update_all(retries_left: job.retries_left - 1, next_attempt_at: next_at, locked_until: nil) # rubocop:disable Rails/SkipsModelValidations
        [ :warn, attempt_line("Delivery failed, retrying", job, result, outcome: "retrying", retry_at: next_at.utc.iso8601) ]
      else
        finish(job, result, now, "failed")
        [ :warn, attempt_line("Delivery failed, gave up", job, result, outcome: "failed") ]
      end
    end

    # Internal: Builds the line for one attempt (CLAUDE.md, Logging), with the event's ingest
    # request id so a search on it finds every attempt. The error is its class
    # (Client::Result#error_class): the text can name the destination's host.
    #
    # message - The String sentence ("Delivery succeeded", "Delivery failed, retrying", ...).
    # job     - The Forwarding::Claim::Job attempted.
    # result  - The Forwarding::Client::Result of the attempt.
    # outcome - The Hash with outcome and, when retrying, retry_at.
    #
    # Returns the String line.
    def attempt_line(message, job, result, **outcome)
      WhqLog.line(message, request_id: job.request_id, organization_id: job.organization_id, endpoint_id: job.endpoint_id, event_id: job.event_id,
                           destination_id: job.destination_id, delivery_id: job.delivery_id, attempt: job.attempt, status: result.status,
                           duration_ms: result.duration_ms, error: result.error_class, **outcome)
    end

    def finish(job, result, now, state)
      update_delivery(job, result, now, state:, completed_at: now)
      DeliveryQueue.where(delivery_id: job.delivery_id).delete_all
    end

    def update_delivery(job, result, now, state:, next_attempt_at: nil, completed_at: nil)
      attempt = { at: now.iso8601(3), number: job.attempt, status: result.status, duration_ms: result.duration_ms,
                  error: result.error, headers: result.headers, body: result.body, request_id: job.request_id }.compact
      Delivery.where(id: job.delivery_id, received_at: job.received_at).update_all( # rubocop:disable Rails/SkipsModelValidations
        [ "attempts = attempts || ?::jsonb, attempts_count = attempts_count + 1, last_status = ?, state = ?, " \
          "next_attempt_at = ?, completed_at = ?, updated_at = ?", [ attempt ].to_json, result.status, state, next_attempt_at, completed_at, now ]
      )
    end

    # Public: Updates each destination's failure streak and pauses it if it has been failing too
    # long. A success resets the streak; failures after it extend it.
    #
    # results - The Array of [Claim::Job, Client::Result] pairs.
    # now - The Time of the batch.
    #
    # Returns nothing.
    def update_destinations(results, now)
      results.group_by { |job, _| job.destination_id }.each do |destination_id, batch|
        outcomes = batch.map { |_, result| result.success? }
        trailing_failures = outcomes.reverse.take_while(&:!).size
        destination = Destination.find_by(id: destination_id) or next

        if trailing_failures < outcomes.size # succeeded at least once, then maybe failed again
          destination.update_columns(consecutive_failures: trailing_failures, failing_since: trailing_failures.positive? ? now : nil) # rubocop:disable Rails/SkipsModelValidations
        else
          destination.update_columns(consecutive_failures: destination.consecutive_failures + trailing_failures, # rubocop:disable Rails/SkipsModelValidations
                                     failing_since: destination.failing_since || now)
        end
        pause_if_failing(destination, now, batch.last.last)
      end
    end

    def pause_if_failing(destination, now, last_result)
      return if destination.paused? || destination.consecutive_failures < Destination::PAUSE_AFTER_FAILURES
      return if destination.failing_since > now - Destination::PAUSE_AFTER

      destination.pause!(last_failure: last_result.status ? "HTTP #{last_result.status}" : last_result.error)
      Rails.logger.warn(WhqLog.line("Destination paused after failing too long, its deliveries are held",
                                    organization_id: destination.organization_id, endpoint_id: destination.endpoint_id, destination_id: destination.id,
                                    outcome: "held"))
    end

    # Public: Cancels a delivery whose event or destination is gone: nothing left to send.
    #
    # delivery_id - The String id of the delivery.
    # received_at - The Time its event was received (finds the partition).
    #
    # Returns nil.
    def cancel(delivery_id, received_at)
      Delivery.where(id: delivery_id, received_at:).update_all(state: "cancelled", next_attempt_at: nil, completed_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      DeliveryQueue.where(delivery_id:).delete_all
      Rails.logger.info(WhqLog.line("Delivery cancelled, its event or destination is gone", delivery_id:, outcome: "skipped"))
      nil
    end
  end
end
