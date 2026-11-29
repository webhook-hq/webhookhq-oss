# Inviting people to an organization (owners and admins). Only owners can invite owners.
module Organizations
  class InvitationsController < ApplicationController
    include OrganizationScoped
    before_action :require_manager
    before_action :set_invitation, only: %i[resend destroy]

    EMAILS_LIMITED = "That's a lot of invitations in an hour. Try again later."

    def create
      @invitation = current_organization.invitations.build(params.expect(invitation: %i[email role]).merge(invited_by: current_user))
      @invitation.errors.add(:role, "can't be given by you") unless current_membership.assignable_roles.include?(@invitation.role)
      @invitation.errors.add(:base, EMAILS_LIMITED) if @invitation.errors.none? && @invitation.valid? && !email_quota?

      audit(role: @invitation.role)
      if @invitation.errors.none? && @invitation.save
        @invitation.deliver
        redirect_to members_url, notice: "Invitation sent to #{@invitation.email}."
      else
        render "organizations/members/index", status: :unprocessable_content
      end
    end

    def resend
      return redirect_to(members_url, alert: EMAILS_LIMITED, status: :see_other) unless email_quota?

      @invitation.renew!
      @invitation.deliver
      redirect_to members_url, notice: "Invitation sent to #{@invitation.email} again.", status: :see_other
    end

    def destroy
      @invitation.destroy!
      redirect_to members_url, notice: "Invitation to #{@invitation.email} revoked.", status: :see_other
    end

    private

    # Admins can't resend or revoke an invitation to become an owner.
    def set_invitation
      @invitation = current_organization.invitations.where(role: current_membership.assignable_roles).find(params[:id])
    end

    def email_quota? = EmailQuota.take(:invitations, 1, user: current_user, organization: current_organization)

    def members_url = organization_settings_members_url(organization_slug: current_organization)
  end
end
