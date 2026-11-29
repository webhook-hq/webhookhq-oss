class User < ApplicationRecord
  include TwoFactorAuthenticatable

  # Security settings for these modules live in config/initializers/devise.rb.
  devise :database_authenticatable, :registerable, :recoverable, :validatable,
         :confirmable, :lockable, :timeoutable, :trackable,
         :omniauthable, omniauth_providers: Identity::PROVIDERS.keys.map(&:to_sym)

  has_many :memberships, dependent: :destroy
  has_many :organizations, through: :memberships
  has_many :identities, dependent: :delete_all
  has_many :access_tokens, dependent: :delete_all
  has_many :consents, dependent: nil # kept when the user is deleted: proof of what they agreed to (Consent)

  # The sign-up form's terms box (ConsentWording.sign_up_terms), required when terms_required is
  # set (Users::RegistrationsController, SocialSignIn).
  attribute :terms_of_service, :boolean
  attr_accessor :terms_required

  normalizes :name, with: ->(name) { name.squish }
  validates :name, presence: true, length: { maximum: 100 }
  validates :time_zone, inclusion: { in: ->(_) { TZInfo::Timezone.all_identifiers }, message: "isn't a known time zone" }, allow_blank: true
  normalizes :time_zone, with: ->(zone) { zone.presence }
  validate(on: :create, if: :terms_required) { errors.add(:base, ConsentWording.sign_up_refusal) unless terms_of_service }

  def first_name = name.split.first

  # Public: Builds the organization and "Default" workspace created at sign-up, owned by this
  # user. Saved together with the user, in the same transaction. Also marks the user for
  # onboarding (Onboarding), where they can rename it.
  #
  # Examples
  #
  #   user = User.new(name: "Priya Patel", email: "priya@acme.com", password: "...")
  #   user.build_personal_organization
  #   user.save! # the organization is named "Priya's organization"
  #
  # Returns the unsaved owner Membership.
  def build_personal_organization
    self.onboarding_pending = true
    organization = Organization.new(name: "#{first_name}'s organization", slug: Organization.available_slug(first_name))
    organization.workspaces.build(name: "Default", slug: "default")
    memberships.build(organization:, role: :owner)
  end

  # Public: Checks whether the user has a password. Users who signed up with GitHub, Google or
  # Microsoft have none until they set one through "Forgot password".
  #
  # Returns true or false.
  def password? = encrypted_password.present?

  # Public: Checks whether removing a connected account would leave the user with no way to
  # sign in.
  #
  # identity - The Identity to remove.
  #
  # Returns true or false.
  def last_sign_in_method?(identity)
    !password? && identities.where.not(id: identity.id).none?
  end

  # Public: Re-checks who's at the keyboard before a destructive change: the password if the user
  # has one, and a two-factor code if that's on.
  #
  # password - The password String typed in (ignored without a password).
  # code     - The authenticator or recovery code String (ignored without two-factor; a recovery
  #            code is used up).
  #
  # Returns true if every check that applies passes, else false.
  def confirm_identity(password:, code:)
    (!password? || valid_password?(password.to_s)) && (!two_factor_enabled? || verify_second_factor(code))
  end

  private

  def password_required?
    return false if new_record? && identities.any? && password.nil?

    super
  end

  # Send Devise's emails (confirmation, password reset, unlock) in the background.
  def send_devise_notification(notification, *args)
    devise_mailer.send(notification, self, *args).deliver_later
  end
end
