# app.webhookhq.test/ sends signed-in users to the workspace they used last, or their first one.
class DashboardController < ApplicationController
  include OrganizationScoped
  skip_before_action :set_organization

  def show
    flash.keep # a notice sent here ("That invitation has expired") belongs to the page we redirect to
    return redirect_to(setup_url) if current_user.onboarding_pending?

    organization = last_organization || current_user.organizations.order("memberships.created_at").first
    return redirect_to(default_workspace_url(organization)) if organization

    render :show
  end

  private

  def last_organization
    current_user.organizations.find_by(slug: session[:last_organization_slug]) if session[:last_organization_slug]
  end
end
