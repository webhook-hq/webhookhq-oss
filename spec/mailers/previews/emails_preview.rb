# Every email with sample data, at app.<domain>/rails/mailers in development. Nothing is saved:
# the records are built in memory.
class EmailsPreview < ActionMailer::Preview
  def confirmation = Devise::Mailer.confirmation_instructions(user, "sample-token")
  def reset_password = Devise::Mailer.reset_password_instructions(user, "sample-token")
  def unlock = Devise::Mailer.unlock_instructions(user, "sample-token")
  def password_changed = Devise::Mailer.password_change(user)
  def email_changed = Devise::Mailer.email_changed(user)

  def invitation
    invitation = Invitation.new(organization:, email: "sam@acme.dev", role: "member", invited_by: user, expires_at: 7.days.from_now)
    InvitationMailer.with(invitation:, token: "sample-token").invitation
  end

  def destination_paused = DestinationMailer.with(destination:, user:, waiting: 212, last_failure: "HTTP 503").paused
  def destination_resumed = DestinationMailer.with(destination:, user:, released: 212).resumed

  def account_deleted = AccountMailer.with(name: user.name, email: user.email).deleted
  def organization_deleted = AccountMailer.with(name: "Sam", email: "sam@acme.dev", organization: organization.name, deleted_by: user.name).organization_deleted

  private

  def user = User.new(name: "Priya Raman", email: "priya@acme.dev")

  def destination
    workspace = Workspace.new(organization:, name: "Production", slug: "production")
    Destination.new(organization: workspace.organization, endpoint: Endpoint.new(workspace:, name: "Stripe", slug: "stripe"),
                    name: "Analytics", url: "https://analytics.acme.dev/hooks/stripe", failing_since: 65.minutes.ago)
  end

  def organization(**attributes)
    Organization.new({ name: "Acme", slug: "acme", time_zone: "UTC" }.merge(attributes))
  end
end
