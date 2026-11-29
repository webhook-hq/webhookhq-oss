# An organization's home redirects to its first workspace. New organizations start with a
# "Default" workspace.
class OrganizationsController < ApplicationController
  include OrganizationScoped
  skip_before_action :set_organization, only: %i[new create]
  layout -> { action_name == "show" ? "application" : "auth" }

  def new
    @organization = Organization.new
  end

  def create
    attributes = params.expect(organization: %i[name time_zone])
    @organization = Organization.build_for(current_user, name: attributes[:name])
    @organization.time_zone = attributes[:time_zone] if TimeZones.valid?(attributes[:time_zone])
    if @organization.save
      Current.organization = @organization
      redirect_to default_workspace_url(@organization), notice: "#{@organization.name} is ready."
    else
      render :new, status: :unprocessable_content
    end
  end

  def show
    flash.keep # a notice sent here ("Welcome to Acme.") belongs to the workspace page
    redirect_to default_workspace_url(current_organization)
  end
end
