# Password reset. The link in the email also works while signed in, so users without a password
# (signed up with GitHub, Google or Microsoft) can set one from account settings.
#
# A reset proves the email address, not the second factor: a user with two-factor authentication
# who isn't signed in goes on to the code step instead of being signed in, and a lockout stays in
# place (lifting it would hand out fresh tries at the code). Everyone else is unlocked and signed
# in, as Devise does. Asking for the email is rate limited per IP address and email address
# (SignInRateLimits).
module Users
  class PasswordsController < Devise::PasswordsController
    include SignInRateLimits

    skip_before_action :require_no_authentication, only: %i[edit update]
    limit_tries(**EMAILS, per_email: true)

    # Public: Sets the new password from the emailed link (Devise), then signs in or, for users
    # with two-factor authentication, asks for a code.
    #
    # Returns nothing; redirects, or renders the form again with errors.
    def update
      super do |user|
        return after_two_factor_reset(user) if user.errors.empty? && user.two_factor_enabled? && user != current_user
      end
    end

    private

    def after_two_factor_reset(user)
      if user.active_for_authentication?
        flash[:notice] = "Your password is changed. Enter a code from your authenticator app to sign in."
        start_two_factor_sign_in(user)
      elsif user.access_locked?
        redirect_to new_user_session_url, alert: "Your password is changed, but your account is locked after too many tries. " \
                                                 "Use the link in the unlock email, or wait an hour."
      else
        redirect_to new_user_session_url, notice: I18n.t("devise.passwords.updated_not_active")
      end
    end
  end
end
