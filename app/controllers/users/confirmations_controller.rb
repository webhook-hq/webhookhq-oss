# Confirming an email address (Devise), and asking for the confirmation email again, which is
# rate limited per IP address and email address (SignInRateLimits).
module Users
  class ConfirmationsController < Devise::ConfirmationsController
    include SignInRateLimits

    limit_tries(**EMAILS, per_email: true)
  end
end
