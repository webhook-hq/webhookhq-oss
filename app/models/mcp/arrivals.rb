module Mcp
  # Waits for webhooks on behalf of every wait_for_webhook call in this process with one database
  # check a second, however many are waiting: each second, whichever waiting thread's turn comes
  # first checks for all of them in one query and wakes those whose webhook arrived. Waiting threads
  # hand their database connection back, so waits cost threads, not connections. Nothing is shared
  # between processes: a waiter only reads the database, so any process can answer any agent.
  #
  # At most WAITS_PER_PROCESS calls wait at once (WHQ_MCP_WAITS_PER_PROCESS, default 1 for a
  # process that also serves ingest; a process that serves only the MCP host can allow more).
  # Others check once and answer straight away.
  #
  #   Mcp::Arrivals.wait(endpoint_id:, from: 1.minute.ago, type: "invoice.paid", deadline: monotonic + 20)
  #   # => #<data Mcp::Arrivals::Arrival event=#<Event …>, waited=true>
  module Arrivals
    POLL_INTERVAL = 1
    WAITS_PER_PROCESS = Integer(WhqEnv.fetch("MCP_WAITS_PER_PROCESS", "1"))

    Arrival = Data.define(:event, :waited)
    Waiter = Struct.new(:endpoint_id, :from, :type, :event_id, :woken)

    @waiters = []
    @lock = Mutex.new
    @poll_lock = Mutex.new
    @polled_at = -Float::INFINITY

    module_function

    # Public: Waits for the first processed webhook on an endpoint received at or after a
    # time, or checks once without waiting when WAITS_PER_PROCESS calls are already waiting.
    #
    # endpoint_id - The String id of the endpoint.
    # from        - The Time the webhook was received at or after.
    # type        - The String event type the webhook must have, or nil for any.
    # deadline    - The Float monotonic clock time to stop waiting at.
    # cancelled   - A callable that says the request was cancelled (default never).
    #
    # Returns an Arrival: the Event or nil, and whether it waited (false when the process was full).
    def wait(endpoint_id:, from:, type:, deadline:, cancelled: -> { false })
      waiter = Waiter.new(endpoint_id, from, type.presence, nil, Concurrent::Event.new)
      return Arrival.new(event: Event.uncached { matching(waiter).first }, waited: false) unless join(waiter)

      hand_back_connection
      until waiter.event_id || monotonic >= deadline || cancelled.call
        poll
        pause(waiter, [ deadline - monotonic, POLL_INTERVAL ].min) unless waiter.event_id
      end
      Arrival.new(event: waiter.event_id && Event.find_by(id: waiter.event_id), waited: true)
    ensure
      @lock.synchronize { @waiters.delete(waiter) } if waiter
    end

    # Internal: Checks for every waiter that hasn't had its webhook yet, unless another thread
    # checked less than POLL_INTERVAL ago or is checking now.
    #
    # Returns nothing.
    def poll
      return unless @poll_lock.try_lock

      begin
        return if monotonic - @polled_at < POLL_INTERVAL

        @polled_at = monotonic
        waiting = @lock.synchronize { @waiters.reject(&:event_id) }
        first(waiting).each do |index, id|
          waiting[index].event_id = id
          waiting[index].woken.set
        end
      rescue ActiveRecord::ActiveRecordError => e
        # The waiters keep waiting and the next turn checks again; their deadlines still hold.
        Rails.logger.warn(WhqLog.line("MCP arrivals check failed", error: e.class.name, waiting: waiting&.size, outcome: "retrying"))
      ensure
        @poll_lock.unlock
      end
    end

    # Internal: Finds each waiter's first matching webhook in one query (a UNION ALL of one indexed
    # lookup per waiter), past the query cache: bin/events marks webhooks processed in another
    # process, so a cached answer would never change.
    #
    # Returns a Hash of the waiter's index in waiters => the String id of its Event.
    def first(waiters)
      return {} if waiters.empty?

      union = waiters.each_with_index.map { |waiter, index| "(#{matching(waiter).select(:id, Arel.sql("#{index} AS waiter")).to_sql})" }.join(" UNION ALL ")
      rows = Event.uncached { Event.with_connection { it.select_rows(union) } }
      rows.to_h { |id, index| [ index.to_i, id ] }
    end

    def matching(waiter)
      scope = Event.where(endpoint_id: waiter.endpoint_id, received_at: waiter.from..).where.not(processed_at: nil)
      scope = scope.where(event_type: waiter.type) if waiter.type
      scope.reorder(:received_at).limit(1)
    end

    def join(waiter)
      @lock.synchronize do
        next false if @waiters.size >= WAITS_PER_PROCESS

        @waiters << waiter
        true
      end
    end

    # Internal: Returns the request's database connection to the pool while it waits (it's taken
    # again for the next query), unless a transaction holds it.
    #
    # Returns nothing.
    def hand_back_connection
      pool = Event.connection_pool
      pool.release_connection unless pool.active_connection&.transaction_open?
    end

    def monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    # Internal: Waits until the waiter is woken or the seconds pass (stubbed in specs). Other
    # requests may load code meanwhile: in development, reloaded classes would otherwise wait for
    # this whole request.
    #
    # Returns nothing.
    def pause(waiter, seconds)
      ActiveSupport::Dependencies.interlock.permit_concurrent_loads { waiter.woken.wait(seconds.clamp(0, POLL_INTERVAL)) }
    end
  end
end
