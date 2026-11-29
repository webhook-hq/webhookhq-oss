# Unlocking a locked account (Devise), and asking for the unlock email again, which is rate
# limited per IP address and email address (SignInRateLimits).
module Users
  class UnlocksController < Devise::UnlocksController
    include SignInRateLimits

    limit_tries(**EMAILS, per_email: true)
  end
end
