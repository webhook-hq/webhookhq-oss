# Loads the workspace from the URL (app.webhookhq.test/<organization>/<workspace>/...) through the
# member's organization, so another organization's workspace is a 404. Every member can open
# every workspace of their organization.
module WorkspaceScoped
  extend ActiveSupport::Concern
  include OrganizationScoped

  included do
    before_action :set_workspace
    helper_method :current_workspace
  end

  private

  def set_workspace
    Current.workspace = current_organization.workspaces.find_by!(slug: params[:workspace_slug])
    session[:last_organization_slug] = current_organization.slug
  end

  def current_workspace = Current.workspace
end
