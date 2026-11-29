# A user's role in an organization. Every member opens every workspace and changes its endpoints,
# destinations and replays; admins also manage members, workspaces, service tokens and settings;
# owners also manage other owners and can delete the organization.
class Membership < ApplicationRecord
  include Versioned
  versioned

  belongs_to :organization
  belongs_to :user

  enum :role, { owner: "owner", admin: "admin", member: "member" }, validate: true

  validates :user_id, uniqueness: { scope: :organization_id, message: "is already a member" }
  validate :organization_keeps_an_owner, on: :update
  before_destroy :ensure_not_last_owner
  # A member who leaves loses their personal tokens for this organization.
  after_destroy { organization.access_tokens.where(user_id:).delete_all }

  def manager? = owner? || admin?

  # Public: Checks whether another member can manage this one. Owners manage everyone; admins
  # manage admins and members but can't touch owners.
  #
  # actor - The acting member's Membership.
  #
  # Returns true or false.
  def manageable_by?(actor) = actor.owner? || (actor.admin? && !owner?)

  # Public: Lists the roles this member can give others, in invitations and role changes.
  #
  # Returns an Array of role Strings (empty for members).
  def assignable_roles
    if owner? then self.class.roles.keys
    elsif admin? then %w[admin member]
    else []
    end
  end

  # Public: Checks whether this is the organization's only owner, who can't step down or leave
  # until there's another.
  #
  # Returns true or false.
  def last_owner?
    owner? && organization.memberships.owner.where.not(id:).none?
  end

  private

  def organization_keeps_an_owner
    errors.add(:role, "can't change: the organization needs at least one owner") if role_changed?(from: "owner") && organization.memberships.owner.where.not(id:).none?
  end

  def ensure_not_last_owner
    return unless last_owner? && !destroyed_by_association

    errors.add(:base, "The organization needs at least one owner")
    throw :abort
  end
end
