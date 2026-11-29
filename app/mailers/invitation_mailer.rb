class InvitationMailer < ApplicationMailer
  helper :roles

  def invitation
    @invitation = params[:invitation]
    @inviter = @invitation.invited_by
    @url = invitation_url(token: params[:token])
    from = @inviter ? "#{@inviter.name} invited you" : "You're invited"
    mail to: @invitation.email, subject: "#{from} to join #{@invitation.organization.name} on WebhookHQ"
  end
end
