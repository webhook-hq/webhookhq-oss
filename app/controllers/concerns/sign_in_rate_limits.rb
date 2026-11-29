# Rate limits on the sign-in forms (Devise's and the two-factor step), counted in Rails.cache
# (Valkey). Going over shows the same form again with an alert and status 429, whether or not an
# account has the email (Devise's paranoid mode), and logs a warning without the email.
#
# Forms that send an email (sign-up, password reset, confirmation and unlock) are limited per IP
# address and per submitted email address, so nobody can have us mail one address over and over.
# The address is kept only as a digest.
module SignInRateLimits
  extend ActiveSupport::Concern

  EMAILS = { to: 5, within: 1.hour }.freeze

  class_methods do
    # Public: Limits submissions of the form (the create action) per IP address and, with
    # per_email, per submitted email address too. The limits run before the controller's other
    # callbacks, so nothing (a password check, an email) happens over the limit.
    #
    # to        - The Integer number of tries allowed.
    # within    - The ActiveSupport::Duration they're counted over.
    # per_email - true to also count per email address (default: false).
    #
    # Examples
    #
    #   limit_tries to: 20, within: 10.minutes
    #   limit_tries(**SignInRateLimits::EMAILS, per_email: true)
    #
    # Returns nothing.
    def limit_tries(to:, within:, per_email: false)
      with = -> { too_many_tries(within) }
      rate_limit(to:, within:, only: :create, by: -> { request.remote_ip }, name: "ip", store: RateLimitStore, with:, prepend: true)
      return unless per_email

      rate_limit(to:, within:, only: :create, by: -> { submitted_email_digest }, name: "email", store: RateLimitStore, with:, prepend: true)
    end
  end

  private

  # Normalised as Devise does (strip, downcase), so case and spaces don't make another address.
  def submitted_email_digest = Digest::SHA256.hexdigest(params.dig(:user, :email).to_s.strip.downcase)

  def too_many_tries(within)
    logger.warn(WhqLog.line("Sign-in form rate limited", form: controller_path, reason: "rate_limited", outcome: "failed"))
    flash.now[:alert] = "Too many tries. Wait up to #{within.inspect}, then try again."
    render_form_again
  end

  # Devise's forms; the two-factor step overrides it.
  def render_form_again
    self.resource = resource_class.new
    @minimum_password_length = resource_class.password_length.min
    render :new, status: :too_many_requests
  end
end
