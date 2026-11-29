module Forwarding
  # The loop behind bin/deliveries. The main thread claims due deliveries (Claim) and records
  # results (Recorder); a pool of sender threads makes the HTTP requests (Client) without touching
  # the database, so no connection is held while a destination takes its time. Several
  # dispatchers can run side by side. On stop, it finishes what's in flight, then returns. Each
  # claim and each batch of results is work no request started, under its own request id
  # (WhqLog.work); each attempt's line carries its event's ingest request id (Recorder).
  class Dispatcher
    IDLE_WAIT = 0.25 # seconds to wait for a result before looking for new work
    ERROR_WAIT = 1

    def initialize(threads: Integer(WhqEnv.fetch("DELIVERY_THREADS", 25)))
      @size = threads
      @work = Thread::Queue.new
      @results = Thread::Queue.new
      @in_flight = 0
    end

    def run(stop: -> { false })
      senders = Array.new(@size) { Thread.new { send_loop } }
      loop do
        record(drain)
        break if stop.call && @in_flight.zero?

        claim unless stop.call
      rescue ActiveRecord::ActiveRecordError, PG::Error => e
        # Not the message: it could quote event data.
        Rails.logger.error(WhqLog.line("Delivery dispatch failed, retrying in a second", error: e.class.name, outcome: "retrying"))
        sleep(ERROR_WAIT)
      end
    ensure
      @work.close
      senders&.each(&:join)
    end

    private

    def claim
      free = @size - @in_flight
      return unless free.positive?

      # The reloader picks up code changes in development; constants are looked up fresh.
      jobs = WhqLog.work { Rails.application.reloader.wrap { ::Forwarding::Claim.call(free) } }
      jobs.each { |job| @work << job }
      @in_flight += jobs.size
    end

    # Waits briefly for the first result, then takes whatever else is ready.
    def drain
      first = @results.pop(timeout: IDLE_WAIT) or return []

      results = [ first ]
      results << @results.pop until @results.empty?
      results
    end

    def record(results)
      return if results.empty?

      WhqLog.work { Rails.application.reloader.wrap { ::Forwarding::Recorder.record(results) } }
    ensure
      @in_flight -= results.size # if recording failed, the leases run out and they're sent again
    end

    def send_loop
      while (job = @work.pop)
        @results << [ job, deliver(job) ]
      end
    end

    # Sender threads outlive code reloads in development, so constants are looked up by their full
    # name (a bare Client would resolve against the unloaded module and raise NameError, killing the
    # thread), and each send runs inside the reloader, so a reload never happens mid-send.
    def deliver(job)
      Rails.application.reloader.wrap { ::Forwarding::Client.deliver(job.request) }
    rescue StandardError => e
      ::Forwarding::Client::Result.new(status: nil, headers: {}, body: nil, duration_ms: 0, error: "Couldn't send: #{e.class.name.demodulize}",
                                       retry_after: nil, error_class: e.class.name)
    end
  end
end
