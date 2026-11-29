# Base for the JSON API (app.webhookhq.test/api/v1). Authenticates with an access token in the
# Authorization header ("Bearer whq_..."); no cookies, no session, no CSRF.
module Api
  module V1
    class BaseController < ActionController::API
      include PaperTrail::Rails::Controller # ActionController::Base has it already; before Auditable, which overrides it
      include Auditable

      # JSON needs no Content Security Policy, and building one would create the session-based
      # nonce (config/initializers/content_security_policy.rb), setting a session cookie.
      before_action { request.content_security_policy = nil }
      include AccessTokenAuthentication
      rate_limit to: 600, within: 1.minute, by: -> { @access_token.id }, store: Rails.cache,
                 with: -> { render_error(:too_many_requests, "rate_limited", "Slow down: at most 600 requests a minute per token.") }

      rescue_from ActiveRecord::RecordNotFound do
        render_error(:not_found, "not_found", "No such #{controller_name.singularize}, or this token can't see it.")
      end

      private

      # What the token can see and change (AccessTokenScope, shared with the MCP server).
      def accessible_workspaces = token_scope.workspaces
      def accessible_endpoints = token_scope.endpoints

      # Errors carry the request id (also in X-Request-Id), so a customer can quote it to support.
      def render_error(status, code, message, **extra)
        render json: { error: code, message:, **extra, request_id: request.request_id }, status:
      end

      def render_invalid(record)
        render_error(:unprocessable_content, "invalid", record.errors.full_messages.to_sentence, errors: record.errors.to_hash(true))
      end

      def render_unauthorized
        headers["WWW-Authenticate"] = %(Bearer realm="WebhookHQ")
        render_error(:unauthorized, "invalid_token", "Missing, expired or revoked access token.")
      end
    end
  end
end
