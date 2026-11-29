# Menus for the app shell's top bar.
module ShellHelper
  def current_organization_for_shell = Current.organization

  def organization_switcher_items
    organizations = current_user.organizations.order(:name)
    items = organizations.map do |organization|
      { key: organization.slug, label: organization.name, href: organization_root_url(organization_slug: organization),
        selected: organization == Current.organization }
    end
    items + [ { key: "divider", type: "divider" },
              { key: "settings", label: "Organization settings", href: organization_settings_url(organization_slug: Current.organization) },
              { key: "new", label: "New organization", href: new_organization_url } ]
  end

  # Public: Builds the tab row under the top bar. Endpoints follows the workspace in the URL,
  # else the organization's first.
  #
  # Returns an Array of tab Hashes (label, url, current).
  def shell_tabs
    organization = Current.organization
    workspace = Current.workspace || organization.workspaces.first
    tabs = []
    if workspace
      tabs << { label: "Endpoints", url: organization_workspace_url(organization_slug: organization, workspace_slug: workspace),
                current: controller_path.in?(%w[workspaces workspaces/endpoints workspaces/events]) }
    end
    tabs + [
      { label: "Workspaces", url: organization_settings_workspaces_url(organization_slug: organization),
        current: controller_path == "organizations/workspaces" },
      { label: "Members", url: organization_settings_members_url(organization_slug: organization),
        current: controller_path.in?(%w[organizations/members organizations/invitations]) },
      { label: "Access tokens", url: organization_settings_access_tokens_url(organization_slug: organization),
        current: controller_path == "organizations/access_tokens" },
      { label: "Settings", url: organization_settings_url(organization_slug: organization), current: controller_path == "organizations/settings" }
    ]
  end

  def workspace_switcher_items
    workspaces = Current.organization.workspaces
    items = workspaces.map do |workspace|
      { key: workspace.slug, label: workspace.name, selected: workspace == Current.workspace,
        href: organization_workspace_url(organization_slug: Current.organization, workspace_slug: workspace) }
    end
    items + [ { key: "divider", type: "divider" },
              { key: "manage", label: "Manage workspaces", href: organization_settings_workspaces_url(organization_slug: Current.organization) } ]
  end

  def account_menu_items
    [
      { key: "account", label: "Account settings", href: edit_user_registration_url },
      { key: "divider", type: "divider" },
      { key: "sign-out", label: "Sign out", href: destroy_user_session_url, method: "delete", danger: true }
    ]
  end
end
