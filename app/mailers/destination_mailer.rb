# Destinations paused after failing for an hour (Destination#pause!) and resumed again, to the
# organization's owners and admins (Organization#managers). Destinations are named by
# label and host only: their URLs can carry credentials in the path or query.
class DestinationMailer < ApplicationMailer
  before_action do
    @destination, @user = params.values_at(:destination, :user)
    @endpoint = @destination.endpoint
    @organization = @destination.organization
    @host = @destination.uri&.host
    @label = @destination.name || @host
    @url = edit_organization_workspace_endpoint_url(organization_slug: @organization, workspace_slug: @endpoint.workspace,
                                                    slug: @endpoint, anchor: "destinations")
  end

  def paused
    @waiting, @last_failure = params.values_at(:waiting, :last_failure)
    @failing_since = @destination.failing_since&.in_time_zone(@user.time_zone.presence || @organization.time_zone)
    @retention_days = EventRetention.days
    mail to: @user.email, subject: "Deliveries to #{@label} are paused"
  end

  def resumed
    @released = params[:released]
    mail to: @user.email, subject: "Deliveries to #{@label} have resumed"
  end
end
