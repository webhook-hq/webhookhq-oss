require "securerandom"

# WebhookHQ's own log lines (CLAUDE.md, Logging): Rails' text format, a short sentence then
# key=value ids, tagged with the process and the request id so one search finds every line about
# a webhook, delivery, job or request. Required by config/application.rb (not autoloaded), since
# the production logger uses it.
#
# Examples
#
#   Rails.logger.info(WhqLog.line("Delivery failed", event_id: event.id, status: 503, attempt: 2))
#   # => "Delivery failed event_id=8c1e… status=503 attempt=2"
module WhqLog
  module_function

  # Public: Names the process this is (the first tag on every line), from the program that
  # started it.
  #
  # Returns the String name: "web", "jobs", "events" or "deliveries".
  def process = @process ||= process_for($PROGRAM_NAME)

  # Public: Names the process a program runs as.
  #
  # program - The String path of the program ($PROGRAM_NAME), e.g. "bin/deliveries".
  #
  # Examples
  #
  #   WhqLog.process_for("bin/events")  # => "events"
  #   WhqLog.process_for("bin/rails")   # => "web"
  #
  # Returns the String name: "jobs", "events" or "deliveries" for those programs, else "web".
  def process_for(program)
    name = File.basename(program)
    %w[jobs events deliveries].include?(name) ? name : "web"
  end

  # Public: Builds a line: the message, then each pair as key=value. Nil values are left out;
  # values with spaces, quotes, = or control characters are quoted and escaped, and control
  # characters in the message are escaped, so nothing can break a line or forge another.
  #
  # message - The String sentence, without data.
  # pairs   - The Hash of keys (CLAUDE.md, Logging) to ids, statuses, durations or error classes.
  #
  # Examples
  #
  #   WhqLog.line("Webhook refused", reason: "endpoint_auth", endpoint_id: "6b0…", status: 401)
  #   # => "Webhook refused reason=endpoint_auth endpoint_id=6b0… status=401"
  #
  #   WhqLog.line("Created x\n[AUDIT] y", slug: "a\e[0m")
  #   # => "Created x\\n[AUDIT] y slug=\"a\\e[0m\""
  #
  # Returns the String line.
  def line(message, **pairs)
    pairs.each_with_object(escape(message.to_s)) do |(key, value), text|
      next if value.nil?

      value = value.to_s
      text << " #{key}=#{value.match?(/[[:cntrl:]\s"=]/) ? value.inspect : value}"
    end
  end

  # Public: Escapes control characters (newlines, escape sequences, NUL, DEL) the way inspect
  # does, so a message can't end a line or color the terminal.
  #
  # text - The String to escape.
  #
  # Examples
  #
  #   WhqLog.escape("a\nb")  # => "a\\nb"
  #
  # Returns a new String.
  def escape(text) = text.gsub(/[[:cntrl:]]/) { |character| character.inspect[1..-2] }

  # Public: Runs work no request started (a batch of events or deliveries, a scheduled job) under
  # a request id: set as Current.request_id, so jobs it enqueues carry it, and as the log tag.
  #
  # request_id - The String id to use (default: a new UUID).
  # process    - The String process tag for its lines, or nil to keep this process's
  #              (default: nil); jobs pass "jobs", since production runs them inside Puma.
  #
  # Yields the String request id.
  #
  # Returns the block's result.
  def work(request_id = SecureRandom.uuid, process: nil)
    previous = ActiveSupport::IsolatedExecutionState[:whq_process]
    ActiveSupport::IsolatedExecutionState[:whq_process] = process if process
    Current.set(request_id:) do
      Rails.logger.tagged(request_id) { yield request_id }
    end
  ensure
    ActiveSupport::IsolatedExecutionState[:whq_process] = previous
  end

  # Public: Gives every Active Job (ours, mail deliveries, Turbo broadcasts) the request id of the
  # work that enqueued it (Current.request_id: a request, a batch of events or deliveries, another
  # job) and runs it under that id: it's the log tag of every line the job writes, Active Job's own
  # "Performing", "Performed" and "Error performing" lines included, and what the jobs it enqueues
  # carry in turn. A job no request started (a scheduled one) gets a new id when it runs.
  # Prepended to ActiveJob::Base by config/initializers/job_request_id.rb.
  module JobRequestId
    attr_accessor :request_id

    # Public: Builds the job, taking the current request id.
    #
    # Returns nothing.
    def initialize(...)
      super
      @request_id = Current.request_id
    end

    # Public: Serializes the job for the queue, with its request id.
    #
    # Returns the Hash of job data.
    def serialize = super.merge("request_id" => request_id)

    # Public: Restores the job from the queue, with its request id.
    #
    # job_data - The Hash of job data, as serialize made it.
    #
    # Returns nothing.
    def deserialize(job_data)
      super
      self.request_id = job_data["request_id"]
    end

    # Public: Runs the job under its request id (a new UUID if nothing gave it one), its lines
    # tagged [jobs] wherever it runs (production runs jobs inside Puma).
    #
    # Returns the job's result.
    def perform_now
      self.request_id ||= SecureRandom.uuid
      WhqLog.work(request_id, process: "jobs") { super }
    end
  end

  # Public: Formats lines for the production logger: Rails' plain lines, each starting with the
  # process tag (or [jobs] while a job runs), so lines of every process carry it, from any
  # thread, whatever else is tagged. Warnings and errors also say their level, so they can be
  # searched for; info lines look as they do in Rails.
  class Formatter < ::Logger::Formatter
    QUIET_LEVELS = %w[DEBUG INFO ANY].freeze

    # Public: Builds the formatter for a process.
    #
    # process - The String process name (default: WhqLog.process).
    def initialize(process = WhqLog.process)
      super()
      @process = process
    end

    # Public: Formats one log entry. Logger calls it; the time and program name are left out, as
    # in Rails' own log.
    #
    # severity - The String level ("INFO", "WARN", ...).
    # message  - The String message, with Rails' tags already in front.
    #
    # Examples
    #
    #   "[web] [8c1e…] Webhook accepted …"
    #   "[deliveries] WARN [91b2…] Delivery failed, retrying …"
    #
    # Returns the String line, with a newline.
    def call(severity, _time, _progname, message)
      process = ActiveSupport::IsolatedExecutionState[:whq_process] || @process
      level = " #{severity}" unless QUIET_LEVELS.include?(severity)
      "[#{process}]#{level} #{message}\n"
    end
  end
end
