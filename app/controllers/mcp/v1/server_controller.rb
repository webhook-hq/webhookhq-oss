# The MCP server for coding agents: mcp.<domain>/v1/mcp (Mcp::Server, decision 0021). JSON-RPC
# over POST, stateless, authenticated with an access token like the REST API
# ("Authorization: Bearer whq_..."; AccessTokenAuthentication). No cookies, no
# session. One audit line and one log line per request, with the method, the tool and ids; never
# arguments, bodies or headers.
module Mcp
  module V1
    class ServerController < ActionController::API
      include PaperTrail::Rails::Controller # before Auditable, which overrides it
      include Auditable

      # JSON needs no Content Security Policy, and building one would set a session cookie (Api::V1::BaseController).
      before_action { request.content_security_policy = nil }
      # The SDK reads the body itself: Rails never parses it into params (McpRawBody).
      wrap_parameters false
      include AccessTokenAuthentication
      rate_limit to: 300, within: 1.minute, by: -> { @access_token.id }, store: RateLimitStore,
                 with: -> { render_rpc_error(:too_many_requests, "rate_limited", "Slow down: at most 300 requests a minute per token.") }

      def handle
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        @call = Mcp::Call.new
        status, headers, body = Mcp::Server.transport(scope: token_scope, call: @call).handle_request(request)
        headers.each { |name, value| response.headers[name] = value }
        body = Array(body).join
        body.empty? ? head(status) : render(body:, status:, content_type: headers["content-type"] || "application/json")
        log(status, started)
        audit(mcp_request: @call.label, **@call.ids)
      end

      private

      # Errors from before the server runs (no token, too many requests) are JSON-RPC errors too,
      # with the request's id when it has one, and our request id to quote to support.
      def render_rpc_error(status, code, message)
        render json: { jsonrpc: "2.0", id: request_rpc_id, error: { code: -32_000, message:, data: { error: code, request_id: request.request_id } } }, status:
      end

      def render_unauthorized
        headers["WWW-Authenticate"] = %(Bearer realm="WebhookHQ", error="invalid_token")
        render_rpc_error(:unauthorized, "invalid_token", "Missing, expired or revoked access token. Create one under Settings → Access tokens.")
      end

      def request_rpc_id
        id = JSON.parse(request.raw_post)["id"]
        id if id.is_a?(String) || id.is_a?(Integer)
      rescue JSON::ParserError, TypeError, NoMethodError
        nil
      end

      def log(status, started)
        @call.outcome ||= status < 400 ? "ok" : "failed"
        line = WhqLog.line("MCP request answered", method: @call.method, tool: @call.tool, outcome: @call.outcome, reason: @call.reason, status:,
                                                   duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round,
                                                   organization_id: Current.organization.id, token_id: @access_token.id, **@call.ids)
        @call.failed? ? Rails.logger.warn(line) : Rails.logger.info(line)
      end

      # A tool that refused or failed answers 200 with isError: nothing was done.
      def audit_succeeded? = super && !@call&.failed?
    end
  end
end
