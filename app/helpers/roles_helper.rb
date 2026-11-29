# Organization roles as people read them.
module RolesHelper
  ROLE_DESCRIPTIONS = {
    "owner" => "Everything, including deleting the organization",
    "admin" => "Manages members, workspaces and settings",
    "member" => "Uses the organization's workspaces"
  }.freeze

  def role_name(role) = role.to_s.capitalize

  # Public: Puts the indefinite article in front of a role, for sentences.
  #
  # role - The role String or Symbol ("owner", "admin" or "member").
  #
  # Examples
  #
  #   role_with_article("admin")  # => "an admin"
  #   role_with_article(:member)  # => "a member"
  #
  # Returns the String.
  def role_with_article(role) = role.to_s == "member" ? "a member" : "an #{role}"

  def role_options(roles) = roles.map { |role| [ role_name(role), role ] }
end
