# Setting up and turning off two-factor authentication, and replacing recovery codes, from
# account settings. Each change needs a current code, plus the password for users who have one.
# Recovery codes are shown once, in the response; they're never stored in plain text.
class TwoFactorsController < ApplicationController
  before_action :require_enabled, only: %i[show destroy recovery_codes]

  def show; end

  def new
    return redirect_to(edit_user_registration_url, notice: "Two-factor authentication is already on.") if current_user.two_factor_enabled?

    current_user.prepare_two_factor!
  end

  def create
    return render_new("That password isn't right.") unless password_confirmed?

    @recovery_codes = current_user.enable_two_factor!(params[:code])
    return render_new("That code didn't work. Enter the newest code from your app.") unless @recovery_codes

    flash.now[:notice] = "Two-factor authentication is on."
    no_store
    render :recovery_codes
  end

  def destroy
    if password_confirmed? && current_user.verify_second_factor(params[:code])
      current_user.disable_two_factor!
      redirect_to edit_user_registration_url, notice: "Two-factor authentication is off.", status: :see_other
    else
      redirect_to two_factor_url, alert: "Two-factor authentication is still on: the code or password wasn't right.", status: :see_other
    end
  end

  def recovery_codes
    unless password_confirmed? && current_user.verify_second_factor(params[:code])
      return redirect_to(two_factor_url, alert: "The code or password wasn't right.", status: :see_other)
    end

    @recovery_codes = current_user.regenerate_recovery_codes!
    flash.now[:notice] = "New recovery codes created. The old ones no longer work."
    no_store
    render :recovery_codes
  end

  private

  def password_confirmed?
    !current_user.password? || current_user.valid_password?(params[:current_password])
  end

  def require_enabled
    redirect_to edit_user_registration_url, status: :see_other unless current_user.two_factor_enabled?
  end

  def render_new(message)
    flash.now[:alert] = message
    render :new, status: :unprocessable_content
  end
end
