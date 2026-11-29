# Email and password sign-in. For users with two-factor authentication, a correct password
# leads to the code step (TwoFactorChallengesController) instead of signing in. Anything else
# (wrong password, locked or unconfirmed account) goes through Devise as usual, so failed
# attempts still count towards the lockout and the messages stay the same. Rate limited per IP
# address (SignInRateLimits).
module Users
  class SessionsController < Devise::SessionsController
    include SignInRateLimits

    prepend_before_action :check_two_factor, only: :create
    limit_tries to: 20, within: 10.minutes # declared after check_two_factor so it runs before it

    private

    def check_two_factor
      credentials = params.fetch(:user, {}).permit(:email, :password)
      user = User.find_for_authentication(email: credentials[:email].to_s)
      return unless user&.two_factor_enabled? && user.active_for_authentication? && user.valid_password?(credentials[:password])

      start_two_factor_sign_in(user)
    end
  end
end
