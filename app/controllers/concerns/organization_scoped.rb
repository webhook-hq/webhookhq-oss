# Loads the organization from the URL (app.webhookhq.test/<organization>/...), but only through
# the signed-in user's memberships. An organization the user doesn't belong to is a 404, so its
# existence isn't revealed. Every query in these controllers goes through Current.organization.
module OrganizationScoped
  extend ActiveSupport::Concern

  included do
    before_action :set_organization
    helper_method :current_organization, :current_membership
  end

  private

  def set_organization
    Current.membership = current_user.memberships.joins(:organization).includes(:organization)
                                     .find_by(organizations: { slug: params[:organization_slug] })
    return redirect_from_old_slug unless Current.membership

    Current.organization = Current.membership.organization
    Time.zone = viewer_time_zone
  end

  # Bookmarks and emailed links keep working after a rename: a member opening a page under one
  # of the organization's earlier slugs (OrganizationSlugAlias) is sent to the same page under
  # the current one. A slug some organization holds now is never an old one, and form posts
  # aren't redirected (a 301 would turn them into GETs); everything else stays a 404.
  def redirect_from_old_slug
    old_slug = params[:organization_slug]
    organization = current_user.organizations.joins(:slug_aliases).find_by(organization_slug_aliases: { slug: old_slug })
    raise ActiveRecord::RecordNotFound if organization.nil? || !(request.get? || request.head?) || Organization.exists?(slug: old_slug)
    path = "/#{organization.slug}#{request.path.delete_prefix("/#{old_slug}")}"
    redirect_to "#{request.base_url}#{path}#{"?#{request.query_string}" if request.query_string.present?}", status: :moved_permanently
  end

  def current_organization = Current.organization
  def current_membership = Current.membership

  def require_manager
    return if current_membership.manager?

    redirect_to organization_root_url(organization_slug: current_organization), alert: "Only owners and admins can change organization settings."
  end

  # The workspace to show when no workspace is in the URL: the organization's first.
  def default_workspace_url(organization)
    workspace = organization.workspaces.first
    return organization_settings_workspaces_url(organization_slug: organization) unless workspace

    organization_workspace_url(organization_slug: organization, workspace_slug: workspace)
  end
end
