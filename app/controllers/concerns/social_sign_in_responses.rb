# Where a GitHub, Google or Microsoft sign-in goes next, from its SocialSignIn result: shared by
# the provider callback (Users::OmniauthCallbacksController) and the terms step a new account
# passes first (SocialSignUpsController).
module SocialSignInResponses
  extend ActiveSupport::Concern

  SIGN_UP_SESSION_KEY = :social_sign_up
  SIGN_UP_TTL = 15.minutes

  private

  # Signs in, asks for the terms or the second factor, or explains what went wrong.
  def respond_to_social_sign_in(sign_in, result)
    name = sign_in.provider_name
    case result.outcome
    when :signed_in, :created
      if result.user.active_for_authentication? && result.user.two_factor_enabled?
        start_two_factor_sign_in(result.user)
      elsif result.user.active_for_authentication?
        flash[:notice] = "Signed in with #{name}."
        sign_in_and_redirect result.user, event: :authentication
      else
        redirect_to new_user_session_url, notice: inactive_message(result.user, name)
      end
    when :terms_needed
      session[SIGN_UP_SESSION_KEY] = sign_in.pending_sign_up.merge("expires_at" => SIGN_UP_TTL.from_now.to_i)
      redirect_to social_sign_up_url
    when :connected
      redirect_to edit_user_registration_url, notice: "#{name} account connected."
    when :taken
      redirect_to edit_user_registration_url, alert: "That #{name} account is connected to another WebhookHQ account."
    when :already_connected
      redirect_to edit_user_registration_url, alert: "You already have a #{name} account connected. Disconnect it first."
    when :no_email
      redirect_to new_user_session_url, alert: "#{name} didn't share a verified email address. Add one to your #{name} account, or sign up with email."
    when :unverified_email
      redirect_to new_user_session_url, alert: "An account with that email already exists. Sign in with your password, then connect #{name} in account settings."
    when :unverified_new_email
      redirect_to sign_up_url, alert: "#{name} hasn't verified that account's email address, so it can't create a WebhookHQ account. " \
                                      "Sign up with your email and a password instead."
    end
  end

  def inactive_message(user, name)
    if user.confirmed?
      "Your account can't sign in right now. Check your email for instructions."
    else
      "Almost done: we sent a link to #{user.email}. Confirm your email, then sign in with #{name}."
    end
  end
end
