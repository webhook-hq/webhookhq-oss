# Second step of signing in: a code from the authenticator app, or a recovery code. The user
# comes from the session (start_two_factor_sign_in) for 5 minutes. Wrong codes count towards
# Devise's lockout like wrong passwords, and tries are rate limited per IP address (SignInRateLimits).
class TwoFactorChallengesController < ApplicationController
  include SignInRateLimits

  skip_before_action :authenticate_user!
  before_action :set_user
  limit_tries to: 20, within: 10.minutes
  layout "auth"

  def show; end

  def create
    if @user.verify_second_factor(params.dig(:two_factor, :code))
      session.delete(:two_factor)
      @user.update_column(:failed_attempts, 0) if @user.failed_attempts.positive? # rubocop:disable Rails/SkipsModelValidations
      sign_in(:user, @user)
      redirect_to after_sign_in_path_for(@user), notice: "Signed in successfully."
    else
      record_failed_attempt
    end
  end

  private

  def set_user
    data = session[:two_factor]
    @user = User.find_by(id: data["user_id"]) if data && data["expires_at"].to_i > Time.current.to_i
    return if @user&.two_factor_enabled? && @user.active_for_authentication?

    session.delete(:two_factor)
    redirect_to new_user_session_url, alert: "Please sign in again."
  end

  def render_form_again = render(:show, status: :too_many_requests)

  def record_failed_attempt
    @user.increment_failed_attempts
    if @user.failed_attempts >= User.maximum_attempts
      @user.lock_access!
      session.delete(:two_factor)
      redirect_to new_user_session_url, alert: I18n.t("devise.failure.locked")
    else
      flash.now[:alert] = "That code didn't work. Try the newest code from your app, or a recovery code."
      render :show, status: :unprocessable_content
    end
  end
end
