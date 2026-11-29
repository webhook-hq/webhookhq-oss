# On the ingest host, stops Rails from parsing webhook bodies into params, and keeps webhook
# contents out of the log. Ingest stores the raw body as received, so parsing it would only cost
# time on every webhook, and webhook contents must never reach the logs.
#
# The log gets one line per webhook (CLAUDE.md, Logging): Rails' own request lines (Started,
# Processing, Parameters, Completed) are silenced below warn, since they'd quote the webhook's path
# and quadruple the log at thousands of webhooks a second, and the line the controller leaves in
# LOG_LINE is written once the request is done.
class IngestRawBody
  FILTER_EVERYTHING = [ /.*/ ].freeze
  LOG_LINE = "whq.ingest.log_line".freeze

  # Public: Builds the middleware.
  #
  # app - The Rack application it wraps.
  def initialize(app) = @app = app

  # Public: Handles a request: on the ingest host, without parsing its body or logging Rails'
  # request lines, then writes the controller's one line with the duration; other hosts pass
  # straight through.
  #
  # env - The Hash Rack environment.
  #
  # Returns the Array Rack response: [status Integer, headers Hash, body].
  def call(env)
    return @app.call(env) unless env["HTTP_HOST"].to_s.split(":").first == Rails.configuration.x.hosts.ingest

    env["action_dispatch.request.request_parameters"] = {}
    env["action_dispatch.parameter_filter"] = FILTER_EVERYTHING
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    Rails.logger.silence(Logger::WARN) { @app.call(env) }.tap { log(env, started) }
  end

  private

  # Internal: Writes the webhook's line the controller left in LOG_LINE, with how long the
  # request took; nothing when it left none.
  #
  # env     - The Hash Rack environment.
  # started - The Float monotonic clock reading when the request began.
  #
  # Returns nothing.
  def log(env, started)
    level, line = env[LOG_LINE]
    return unless line

    duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round(1)
    # Rails::Rack::Logger's tags (request id, CF-Ray) stay on until the body is closed, after this.
    Rails.logger.public_send(level, "#{line} duration_ms=#{duration_ms}")
  end
end
