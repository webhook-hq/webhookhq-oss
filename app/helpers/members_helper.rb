# Row actions on the members page.
module MembersHelper
  # Public: Builds the dropdown items for one member: the role changes and removal the current
  # member is allowed to make, or "Leave" on their own row. The last owner gets none: they can't
  # step down or leave.
  #
  # membership - The Membership on the row.
  #
  # Returns an Array of menu item Hashes (key, label, href, method, and confirm for removals),
  # empty for the last owner.
  def member_action_items(membership)
    return [] if membership.last_owner?

    organization = membership.organization
    url = organization_settings_member_url(organization_slug: organization, id: membership)
    items = []

    if membership.manageable_by?(current_membership)
      (current_membership.assignable_roles - [ membership.role ]).each do |role|
        items << { key: "role-#{role}", label: "Make #{role}",
                   href: "#{url}?#{{ membership: { role: } }.to_query}", method: "patch" }
      end
    end

    if membership == current_membership
      items << { key: "divider", type: "divider" } if items.any?
      items << { key: "leave", label: "Leave organization", href: url, method: "delete", danger: true,
                 confirm: "Leave #{organization.name}? You'll lose access to its workspaces." }
    elsif membership.manageable_by?(current_membership)
      items << { key: "divider", type: "divider" } if items.any?
      items << { key: "remove", label: "Remove from organization", href: url, method: "delete", danger: true,
                 confirm: "Remove #{membership.user.name} from #{organization.name}?" }
    end
    items
  end
end
