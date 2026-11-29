# Returns from GitHub, Google and Microsoft (/auth/<provider>/callback). The rules for which
# user signs in, and when an account is created or connected, are in SocialSignIn; a new account
# first agrees to the terms (SocialSignUpsController).
module Users
  class OmniauthCallbacksController < Devise::OmniauthCallbacksController
    include SocialSignInResponses

    Identity::PROVIDERS.each_key do |provider|
      define_method(provider) { handle }
    end

    # Public: Logs why a provider sign-in failed (OmniAuth's failure endpoint: the provider refused
    # or the token exchange failed), with the error's type and class, never its message, which can
    # quote the provider's response; then redirects like Devise.
    #
    # Returns nothing.
    def failure
      logger.warn(WhqLog.line("Provider sign-in failed", provider: failed_strategy&.name, reason: request.env["omniauth.error.type"],
                                                         error: request.env["omniauth.error"]&.class&.name))
      super
    end

    private

    def handle
      sign_in = SocialSignIn.new(request.env["omniauth.auth"], current_user:, invitation: pending_invitation)
      result = sign_in.call
      logger.info(WhqLog.line("Provider sign-in returned", provider: params[:action], result: result.outcome, user_id: result.user&.id))
      respond_to_social_sign_in(sign_in, result)
    end

    def after_omniauth_failure_path_for(_scope) = new_user_session_url
  end
end
