require "rails_helper"

RSpec.describe "Sign-in with GitHub, Google and Microsoft", :perform_jobs do
  before { host! app_host }

  context "with the real OmniAuth middleware" do
    # Test mode skips the request method check.
    around do |example|
      OmniAuth.config.test_mode = false
      example.run
    ensure
      OmniAuth.config.test_mode = true
    end

    it "starts sign-in only with a POST" do
      sign_in create(:user)
      get "/auth/google"

      expect(response).to have_http_status(:not_found)
    end
  end

  it "signs up and signs in with a verified email" do
    mock_social_auth
    sign_up_with_provider("google")

    expect(response).to redirect_to("http://#{app_host}/")
  end

  it "logs what the provider's answer led to, by id, without the email or name", :terms do
    mock_social_auth
    lines = capture_log { sign_up_with_provider("google") }

    expect(lines.grep(/Provider sign-/)).to match([ end_with("Provider sign-in returned provider=google result=terms_needed"),
                                                    end_with("Provider sign-up agreed to the terms provider=google result=created user_id=#{User.sole.id}") ])
  end

  it "creates a new account straight away when no terms are set" do
    mock_social_auth(provider: "github")
    get "/auth/github/callback"

    expect([ response, User.sole.consents ]).to match([ redirect_to("http://#{app_host}/"), [] ])
  end

  describe "a new account, when the operator set terms", :terms do
    before { mock_social_auth(provider: "github") }

    it "asks for the terms before creating it" do
      get "/auth/github/callback"
      follow_redirect!

      expect([ User.count, response.body ]).to match([ 0, include("You're creating a WebhookHQ account for", "sam@example.com", "with GitHub",
                                                                  "I agree to the", TermsHelpers::TERMS_URL, TermsHelpers::PRIVACY_URL) ])
    end

    it "creates no account without the box ticked" do
      get "/auth/github/callback"
      post "/sign-up/continue"

      expect([ response.status, User.count, response.body ]).to match([ 422, 0, include("Agree to the Terms of Service and Privacy Policy") ])
    end

    it "records the terms consent with the account" do
      sign_up_with_provider("github")

      expect(User.sole.consents.sole).to have_attributes(kind: "terms", text: "I agree to the Terms of Service and Privacy Policy.",
                                                         documents: { "terms" => TermsHelpers::TERMS_URL, "privacy" => TermsHelpers::PRIVACY_URL }, ip_address: "127.0.0.1")
    end

    it "keeps the provider's account in the session for a while only" do
      get "/auth/github/callback"
      travel 16.minutes
      post "/sign-up/continue", params: { terms_of_service: "1" }

      expect([ response, User.count ]).to match([ redirect_to("http://#{app_host}/sign-up"), 0 ])
    end

    it "never reaches the terms step for someone with an account" do
      create(:user, email: "sam@example.com")
      get "/auth/github/callback"

      expect(response).to redirect_to("http://#{app_host}/")
    end
  end

  it "logs a provider's refusal with its type, not its message" do
    OmniAuth.config.mock_auth[:google] = :invalid_credentials
    lines = capture_log { get "/auth/google/callback" }

    expect(lines.grep(/Provider sign-in/).sole).to end_with("Provider sign-in failed provider=google reason=invalid_credentials")
  end

  describe "a Microsoft work account whose email its tenant set to someone else's address" do
    let(:work_account) { { provider: "microsoft", uid: "attacker", email: "victim@example.com", email_verified: nil, raw_info: { "tid" => "72f988bf-86f1-41af-91ab-2d7cd011db47" } } }

    it "creates no account and says to sign up with a password" do
      mock_social_auth(**work_account)
      get "/auth/microsoft/callback"
      follow_redirect!

      expect([ User.count, response.body ]).to match([ 0, include("Sign up with your email and a password instead") ])
    end

    def sign_in_with(provider, **)
      mock_social_auth(provider:, **)
      get "/auth/#{provider}/callback"
    end

    it "loses an account left on an unconfirmed user once the address's owner signs in with a verified provider" do
      victim = create(:user, :unconfirmed, email: "victim@example.com")
      victim.identities.create!(provider: "microsoft", uid: "attacker", email: "victim@example.com")
      sign_in_with("github", uid: "owner", email: "victim@example.com")

      expect(victim.identities.reload.map(&:provider)).to eq([ "github" ])
    end
  end

  it "still signs up with GitHub, whose email is always verified" do
    mock_social_auth(provider: "github", email_verified: nil)
    sign_up_with_provider("github")

    expect([ response, User.sole ]).to match([ redirect_to("http://#{app_host}/"), be_confirmed ])
  end

  it "connects an account from account settings" do
    user = create(:user, email: "priya@example.com")
    sign_in user
    mock_social_auth(provider: "github")
    get "/auth/github/callback"

    expect(user.identities.sole.provider).to eq("github")
  end

  it "does not disconnect the only way to sign in" do
    user = SocialSignIn.new(social_auth, current_user: nil, consent: sign_up_terms).call.user
    sign_in user
    delete "/account/connections/#{user.identities.sole.id}"

    expect(user.identities.count).to eq(1)
  end

  it "lets users without a password change their name" do
    user = SocialSignIn.new(social_auth, current_user: nil, consent: sign_up_terms).call.user
    sign_in user
    put "/account", params: { user: { name: "Sam L", email: "eve@example.com" } }

    expect(user.reload).to have_attributes(name: "Sam L", email: "sam@example.com")
  end

  it "emails users without a password a link to set one" do
    sign_in SocialSignIn.new(social_auth, current_user: nil, consent: sign_up_terms).call.user
    post "/account/password-link"

    expect(ActionMailer::Base.deliveries.last.subject).to eq("Choose a new WebhookHQ password")
  end
end
