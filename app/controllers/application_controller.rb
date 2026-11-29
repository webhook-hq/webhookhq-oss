# Base controller for the app (app.webhookhq.test). Ingest has its own base.
class ApplicationController < ActionController::Base
  include Auditable

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  # Others get public/406-unsupported-browser.html, filled in and with its own policy like the
  # other error pages (ErrorPages), since the app's policy would block its inline styles.
  allow_browser versions: :modern, block: :render_unsupported_browser

  before_action :authenticate_user!, unless: :devise_controller?
  before_action { Current.user = current_user }
  around_action :use_viewer_time_zone

  # Sign-in and friends use the centred auth layout; account settings live in the app.
  layout -> { devise_controller? && !(controller_name == "registrations" && action_name.in?(%w[edit update])) ? "auth" : "application" }

  helper_method :pending_invitation

  private

  # Times on pages are shown in the viewer's time zone: theirs, else the organization's (set
  # again once OrganizationScoped has loaded it), else UTC. Stored times are always UTC.
  def use_viewer_time_zone(&) = Time.use_zone(viewer_time_zone, &)

  def viewer_time_zone = current_user&.time_zone || Current.organization&.time_zone || "UTC"

  # For pages that show a secret once (new access token, recovery codes): keep them out of the
  # browser's cache, so the back button can't bring them back.
  def no_store = response.headers["Cache-Control"] = "no-store"

  def render_unsupported_browser
    html, policy = ErrorPages.page(Rails.public_path.join("406-unsupported-browser.html").read, request)
    response.headers[ErrorPages::POLICY_HEADER] = policy
    render html: html.html_safe, status: :not_acceptable, layout: false # placeholders are escaped by ErrorPages.page
  end

  # The invitation whose link this visitor opened before signing in or up (InvitationsController).
  def pending_invitation
    return @pending_invitation if defined?(@pending_invitation)

    invitation = Invitation.includes(:organization).find_by_token(session[:invitation_token])
    @pending_invitation = invitation unless invitation&.expired?
  end

  # The first factor passed (password, or GitHub/Google/Microsoft) for a user with two-factor
  # authentication: remember who, briefly, and ask for a code before signing them in
  # (TwoFactorChallengesController).
  def start_two_factor_sign_in(user)
    session[:two_factor] = { "user_id" => user.id, "expires_at" => 5.minutes.from_now.to_i }
    redirect_to two_factor_challenge_url
  end

  def after_sign_in_path_for(_user)
    pending_invitation ? invitation_url(token: session[:invitation_token]) : app_root_url
  end

  # Signing out from an invitation meant for another email goes back to that invitation.
  def after_sign_out_path_for(_scope)
    params[:invitation_token].present? ? invitation_url(token: params[:invitation_token]) : new_user_session_url
  end
end
