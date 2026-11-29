# Deletes a user's account for good (GDPR right to erasure): no soft delete. Organizations where
# the user is the only member are deleted with everything in them; from the others the user just
# leaves. It's blocked while the user is the only owner of an organization that has other members:
# someone else has to become an owner first, or the organization has to be deleted.
class AccountDeletion
  def initialize(user)
    @user = user
  end

  def organizations_to_delete = memberships.select { |m| sole_member?(m) }.map(&:organization)
  def organizations_to_leave = memberships.reject { |m| sole_member?(m) || blocking?(m) }.map(&:organization)
  def blocking_organizations = memberships.select { |m| blocking?(m) }.map(&:organization)

  def possible? = blocking_organizations.empty?

  def call
    return false unless possible?

    email, name = @user.email, @user.name
    @user.transaction do
      organizations_to_delete.each(&:destroy!)
      @user.reload.destroy!
    end
    AccountMailer.with(email:, name:).deleted.deliver_later
    true
  end

  private

  def memberships
    @memberships ||= @user.memberships.includes(organization: :memberships).to_a
  end

  def sole_member?(membership) = membership.organization.memberships.size == 1

  def blocking?(membership)
    return false if sole_member?(membership) || !membership.owner?

    membership.organization.memberships.none? { |other| other.owner? && other.user_id != @user.id }
  end
end
