# Authenticates a request with an access token in the Authorization header ("Bearer whq_..."),
# for the REST API and the MCP server: no cookies, no session. Sets Current.organization, .user and
# .access_token, and gives the action the token's scope (AccessTokenScope). Each controller says
# how it answers a missing or bad token (render_unauthorized).
module AccessTokenAuthentication
  extend ActiveSupport::Concern
  include ActionController::HttpAuthentication::Token::ControllerMethods

  included do
    before_action :authenticate_access_token
  end

  private

  # Internal: Gives what the token can see and change.
  #
  # Returns the AccessTokenScope.
  def token_scope = @token_scope ||= AccessTokenScope.new(@access_token)

  def authenticate_access_token
    token = authenticate_with_http_token { |raw, _options| AccessToken.authenticate(raw) }
    return render_unauthorized unless token

    Current.organization = token.organization
    Current.user = token.user
    Current.access_token = token
    @access_token = token
  end
end
