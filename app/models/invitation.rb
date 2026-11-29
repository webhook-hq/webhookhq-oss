# An invitation to join an organization, bound to one email address. The link carries a random
# token; only its SHA-256 digest is stored. Accepting requires signing in with that (verified)
# email. Pending invitations are listed until they're accepted, declined, revoked or expired;
# accepting deletes the invitation.
class Invitation < ApplicationRecord
  include Versioned
  versioned

  EXPIRES_IN = 7.days

  belongs_to :organization
  belongs_to :invited_by, class_name: "User", optional: true

  enum :role, { owner: "owner", admin: "admin", member: "member" }, validate: true

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, length: { maximum: 255 }, format: { with: URI::MailTo::EMAIL_REGEXP },
                    uniqueness: { scope: :organization_id, message: "has already been invited" }
  validate :not_already_a_member, on: :create

  before_validation :generate_token, on: :create

  # The raw token, only available right after the invitation is created or renewed.
  attr_reader :token

  def self.digest(token) = Digest::SHA256.hexdigest(token.to_s)

  def self.find_by_token(token)
    find_by(token_digest: digest(token)) if token.present?
  end

  def expired? = expires_at.past?

  # Public: Gives the invitation a new link and a new expiry; the old link stops working.
  #
  # Returns true.
  # Raises ActiveRecord::RecordInvalid if the invitation can't be saved.
  def renew!
    generate_token
    save!
  end

  def deliver
    InvitationMailer.with(invitation: self, token:).invitation.deliver_later
  end

  # Public: Turns the invitation into a membership and deletes it. A user who's already a
  # member keeps their membership and role.
  #
  # user - The signed-in User, whose email must match the invitation's.
  #
  # Returns the Membership.
  # Raises ArgumentError if the user's email isn't the invited one.
  def accept!(user)
    raise ArgumentError, "invitation is for another email" unless user.email.casecmp?(email)

    transaction do
      membership = organization.memberships.find_or_create_by!(user:) { |new_membership| new_membership.role = role }
      destroy!
      membership
    end
  end

  private

  def generate_token
    @token = SecureRandom.urlsafe_base64(32)
    self.token_digest = self.class.digest(@token)
    self.expires_at = EXPIRES_IN.from_now
  end

  def not_already_a_member
    return unless organization && email.present?

    errors.add(:email, "already belongs to a member") if organization.users.exists?(email:)
  end
end
