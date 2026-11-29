# The terms step of signing up with GitHub, Google or Microsoft, when the operator set terms
# (Consent.terms_required?): a provider sign-in that would create an account (SocialSignIn's
# :terms_needed) comes here first, with the provider's account in the session for
# SocialSignInResponses::SIGN_UP_TTL (the provider, its uid, and the email it verified and name;
# never its tokens). Ticking the box (ConsentWording.sign_up_terms) creates the account with its
# terms Consent, in one transaction. People who already have an account never see this.
class SocialSignUpsController < ApplicationController
  include SignInRateLimits
  include SocialSignInResponses

  skip_before_action :authenticate_user!
  before_action :set_pending
  limit_tries to: 20, within: 10.minutes
  layout "auth"

  def show; end

  def create
    unless params[:terms_of_service] == "1"
      flash.now[:alert] = ConsentWording.sign_up_refusal
      return render(:show, status: :unprocessable_content)
    end

    session.delete(SIGN_UP_SESSION_KEY)
    sign_in = SocialSignIn.new(auth, invitation: pending_invitation, consent: Consent.sign_up_terms(request))
    result = sign_in.call
    logger.info(WhqLog.line("Provider sign-up agreed to the terms", provider: @pending["provider"], result: result.outcome, user_id: result.user&.id))
    respond_to_social_sign_in(sign_in, result)
  end

  private

  def set_pending
    return redirect_to(app_root_url) if user_signed_in?

    @pending = session[SIGN_UP_SESSION_KEY]
    return if @pending.is_a?(Hash) && @pending["expires_at"].to_i > Time.current.to_i && Identity::PROVIDERS.key?(@pending["provider"].to_s)

    session.delete(SIGN_UP_SESSION_KEY)
    redirect_to sign_up_url, alert: "That took a while. Continue with your provider again to create your account."
  end

  # The provider's account as SocialSignIn reads it. Only a verified email reached this step
  # (SocialSignIn checks before :terms_needed), so it's marked verified.
  def auth
    OmniAuth::AuthHash.new(provider: @pending["provider"], uid: @pending["uid"],
                           info: { email: @pending["email"], name: @pending["name"], email_verified: true })
  end

  def render_form_again = redirect_to(sign_up_url, alert: flash.now[:alert], status: :see_other)
end
