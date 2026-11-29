# Signs a visitor in, or up, with a GitHub, Google or Microsoft account (an OmniAuth auth hash).
#
# - Signed in already: the account is connected to the current user.
# - A connected account signs in its user.
# - An email the provider has verified that matches a user connects the account to that user.
#   If that user never confirmed their email, their password and any connected accounts are
#   removed: whoever registered it may not own the address, and the provider has just shown that
#   this visitor does.
# - Otherwise, when the provider verified the email, a new confirmed user is created, with their
#   own organization unless they're signing up from an invitation for that email. An email the
#   provider didn't verify never creates a user (:unverified_new_email): anyone can type any
#   address into some providers (a Microsoft work account's mail attribute), and the account
#   would sign its creator in as the address's owner once the owner confirmed it.
#   When the operator set terms (Consent.terms_required?), a new user is created only with the
#   terms consent (consent:, Consent.sign_up_terms); without it the outcome is :terms_needed, and
#   SocialSignUpsController asks for it first.
#
# An email counts as verified when the provider says so: GitHub's strategy only returns the
# verified primary email; OpenID Connect providers send email_verified. Microsoft sends no
# email_verified and its email claim isn't verified for work accounts, so there it counts only for
# personal Microsoft accounts or with the xms_edov ("email domain owner verified") claim.
class SocialSignIn
  MICROSOFT_PERSONAL_TENANT = "9188040d-6c67-4c5b-b112-36a304b66dad".freeze

  # outcome: :signed_in, :created, :connected, :taken (connected to another user),
  # :already_connected (user has another account of this provider), :no_email,
  # :unverified_email (matches an existing user, but the provider didn't verify it),
  # :unverified_new_email (matches no user, and the provider didn't verify it),
  # :terms_needed (would create a user, but the terms haven't been agreed to yet)
  Result = Data.define(:outcome, :user)

  # auth         - The OmniAuth::AuthHash.
  # current_user - The signed-in User, to connect the account to (default: nil).
  # invitation   - The pending Invitation (default: nil).
  # consent      - The Hash of the terms Consent's attributes, when the visitor agreed to the
  #                terms (default: nil: with terms set, a new user isn't created).
  def initialize(auth, current_user: nil, invitation: nil, consent: nil)
    @auth = auth
    @current_user = current_user
    @invitation = invitation
    @consent = consent
  end

  def call
    identity = Identity.find_by(provider:, uid:)
    return connect(identity) if @current_user

    if identity
      identity.update!(email:) if email && identity.email != email
      return result(:signed_in, identity.user)
    end
    return result(:no_email) if email.blank?

    user = User.find_by(email:)
    return result(:unverified_email) if user && !email_verified?
    return link(user) if user
    return result(:unverified_new_email) unless email_verified?

    create_user
  end

  def provider = @auth.provider.to_s
  def provider_name = Identity.provider_name(provider)

  # Public: Gives what's needed to create the user after the terms are agreed to, without the
  # provider's tokens: only an email the provider verified reaches :terms_needed.
  #
  # Returns a Hash of Strings: provider, uid, email and name.
  def pending_sign_up = { "provider" => provider, "uid" => uid, "email" => email, "name" => name }

  private

  def uid = @auth.uid.to_s
  def email = @auth.info.email.presence&.strip&.downcase

  def email_verified?
    return false if email.blank?
    return true if provider == "github"

    claims = @auth.extra&.raw_info || {}
    [ @auth.info.email_verified, claims["xms_edov"] ].any? { |value| ActiveModel::Type::Boolean.new.cast(value) } ||
      claims["tid"] == MICROSOFT_PERSONAL_TENANT
  end

  def connect(identity)
    return result(identity.user == @current_user ? :connected : :taken, @current_user) if identity
    return result(:already_connected, @current_user) if @current_user.identities.exists?(provider:)

    @current_user.identities.create!(provider:, uid:, email:)
    result(:connected, @current_user)
  end

  def link(user)
    User.transaction do
      unless user.confirmed?
        user.identities.destroy_all
        user.update_columns(encrypted_password: "") # rubocop:disable Rails/SkipsModelValidations
        user.confirm
      end
      user.identities.create!(provider:, uid:, email:)
    end
    result(:signed_in, user)
  end

  def create_user
    return result(:terms_needed) if Consent.terms_required? && !@consent

    user = User.new(name:, email:)
    user.consents.build(@consent) if Consent.terms_required?
    user.identities.build(provider:, uid:, email:)
    user.skip_confirmation!
    user.build_personal_organization unless @invitation&.email == email
    user.save!
    result(:created, user)
  end

  def name
    (@auth.info.name.presence || @auth.info.nickname.presence || email.split("@").first).squish.first(100)
  end

  def result(outcome, user = nil) = Result.new(outcome:, user:)
end
