# The page an invitation email links to. Signed out, it offers sign-in or sign-up and remembers
# the invitation in the session, so the visitor comes back here afterwards (sign-up from an
# invitation creates no organization of its own). Signed in, it accepts or declines, but only
# for the invited email.
class InvitationsController < ApplicationController
  skip_before_action :authenticate_user!, only: :show
  before_action :set_invitation, except: :join
  before_action :require_invited_user, only: %i[accept destroy]
  layout "auth"

  def show
    session[:invitation_token] = params[:token]
  end

  def accept
    membership = @invitation.accept!(current_user)
    Current.organization = membership.organization # the organization's audit trail shows who joined
    session.delete(:invitation_token)
    redirect_to organization_root_url(organization_slug: membership.organization),
                notice: "Welcome to #{membership.organization.name}.", status: :see_other
  end

  # Public: Accepts an invitation for the signed-in user's email from the app, without the email
  # link: they've already proved the address by confirming it.
  #
  # Returns nothing; redirects to the organization, or to the app with an alert when the
  # invitation has expired.
  # Raises ActiveRecord::RecordNotFound (a 404) if no invitation for the user's email has the id.
  def join
    invitation = Invitation.where(email: current_user.email.downcase).find(params[:id])
    return redirect_to(app_root_url, alert: "That invitation has expired. Ask for a new one.", status: :see_other) if invitation.expired?

    membership = invitation.accept!(current_user)
    Current.organization = membership.organization
    redirect_to organization_root_url(organization_slug: membership.organization),
                notice: "Welcome to #{membership.organization.name}.", status: :see_other
  end

  def destroy
    @invitation.destroy!
    session.delete(:invitation_token)
    redirect_to app_root_url, notice: "Invitation to #{@invitation.organization.name} declined.", status: :see_other
  end

  private

  def set_invitation
    @invitation = Invitation.includes(:organization, :invited_by).find_by_token(params[:token])
    return if @invitation && !@invitation.expired?

    session.delete(:invitation_token)
    render :invalid, status: :not_found
  end

  def require_invited_user
    redirect_to invitation_url(token: params[:token]) unless current_user.email.casecmp?(@invitation.email)
  end
end
