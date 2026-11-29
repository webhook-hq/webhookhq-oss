# On the MCP host, stops Rails from parsing JSON-RPC bodies into params and keeps them out of the
# log: the SDK reads the raw body itself (Mcp::Server), a bad body must get a JSON-RPC parse
# error rather than Rails' 400 page, and tool arguments (searches, URLs, confirmations) don't
# belong in Rails' "Parameters:" line. Mcp::V1::ServerController logs one line per request with ids.
class McpRawBody
  FILTER_EVERYTHING = [ /.*/ ].freeze

  # Public: Builds the middleware.
  #
  # app - The Rack application it wraps.
  def initialize(app) = @app = app

  # Public: Handles a request, without parsing its body on the MCP host; other hosts pass
  # straight through.
  #
  # env - The Hash Rack environment.
  #
  # Returns the Array Rack response: [status Integer, headers Hash, body].
  def call(env)
    if env["HTTP_HOST"].to_s.split(":").first == Rails.configuration.x.hosts.mcp
      env["action_dispatch.request.request_parameters"] = {}
      env["action_dispatch.parameter_filter"] = FILTER_EVERYTHING
    end
    @app.call(env)
  end
end
