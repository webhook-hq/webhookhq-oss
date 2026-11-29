# Sign-in with GitHub, Google and Microsoft in specs: OmniAuth returns mock_auth instead of
# calling the provider. Build the auth hash with social_auth.
OmniAuth.config.test_mode = true

module SocialAuthHelpers
  def social_auth(provider: "google", uid: "123", email: "sam@example.com", name: "Sam Lee", email_verified: true, raw_info: {})
    OmniAuth::AuthHash.new(provider:, uid:, info: { email:, name:, email_verified: }, extra: { raw_info: })
  end

  def mock_social_auth(**)
    auth = social_auth(**)
    OmniAuth.config.mock_auth[auth.provider.to_sym] = auth
  end

  # The terms consent a new account gives on the sign-up step (Consent.sign_up_terms), for
  # SocialSignIn.new(..., consent:).
  def sign_up_terms = { kind: "terms", text: ConsentWording.sign_up_terms, documents: Consent.documents, accepted_at: Time.current }

  # Request specs: returns from the provider and, when that would create an account, ticks the
  # terms on the sign-up step (SocialSignUpsController).
  def sign_up_with_provider(provider)
    get "/auth/#{provider}/callback"
    post "/sign-up/continue", params: { terms_of_service: "1" } if response.redirect? && URI(response.location).path == "/sign-up/continue"
  end
end

RSpec.configure do |config|
  config.include SocialAuthHelpers
  config.after { OmniAuth.config.mock_auth.clear }
end
