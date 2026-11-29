require "rails_helper"

RSpec.describe SocialSignIn do
  def sign_in_with(current_user: nil, invitation: nil, consent: sign_up_terms, **)
    described_class.new(social_auth(**), current_user:, invitation:, consent:).call
  end

  it "asks for the terms before creating a user, when the operator set them", :terms do
    expect([ sign_in_with(consent: nil).outcome, User.count ]).to eq([ :terms_needed, 0 ])
  end

  it "creates the user with the terms consent it was given", :terms do
    user = sign_in_with.user

    expect(user.consents.sole).to have_attributes(kind: "terms", text: "I agree to the Terms of Service and Privacy Policy.")
  end

  it "creates the user without asking, and without a consent, when no terms are set" do
    result = sign_in_with(consent: nil)

    expect([ result.outcome, result.user.consents ]).to eq([ :created, [] ])
  end

  it "signs an existing user in without asking for the terms", :terms do
    user = create(:user, email: "sam@example.com")

    expect(sign_in_with(consent: nil)).to have_attributes(outcome: :signed_in, user:)
  end

  it "creates a confirmed user with their own organization" do
    user = sign_in_with.user

    expect(user).to have_attributes(confirmed?: true, name: "Sam Lee", organizations: [ have_attributes(name: "Sam's organization") ])
  end

  it "signs a connected account's user in" do
    user = sign_in_with.user

    expect(sign_in_with).to have_attributes(outcome: :signed_in, user:)
  end

  it "creates no organization when signing up from an invitation for that email" do
    invitation = create(:invitation, email: "sam@example.com")

    expect(sign_in_with(invitation:).user.organizations).to be_empty
  end

  it "connects the account to a user with the same verified email" do
    user = create(:user, email: "sam@example.com")

    expect(sign_in_with).to have_attributes(outcome: :signed_in, user:)
  end

  it "clears the password of an unconfirmed user it connects to" do
    user = create(:user, :unconfirmed, email: "sam@example.com")
    sign_in_with

    expect(user.reload).to have_attributes(password?: false, confirmed?: true)
  end

  it "does not connect to an existing user when the provider didn't verify the email" do
    create(:user, email: "sam@example.com")

    expect(sign_in_with(email_verified: false).outcome).to eq(:unverified_email)
  end

  it "creates no user when the provider didn't verify the email" do
    result = sign_in_with(email_verified: false)

    expect([ result.outcome, User.count, Identity.count ]).to eq([ :unverified_new_email, 0, 0 ])
  end

  it "removes the connected accounts of an unconfirmed user it connects to, which nobody proved" do
    user = create(:user, :unconfirmed, email: "sam@example.com")
    user.identities.create!(provider: "microsoft", uid: "someone-else", email: "sam@example.com")
    sign_in_with(provider: "google", uid: "the-owner")

    expect(user.identities.reload.map { [ it.provider, it.uid ] }).to eq([ [ "google", "the-owner" ] ])
  end

  it "needs an email" do
    expect(sign_in_with(email: nil).outcome).to eq(:no_email)
  end

  it "trusts GitHub's email, which its strategy only returns when verified" do
    expect(sign_in_with(provider: "github", email_verified: nil).user).to be_confirmed
  end

  describe "Microsoft" do
    let(:work_tenant) { "72f988bf-86f1-41af-91ab-2d7cd011db47" }

    it "trusts the email of personal accounts" do
      user = sign_in_with(provider: "microsoft", email_verified: nil, raw_info: { "tid" => SocialSignIn::MICROSOFT_PERSONAL_TENANT }).user

      expect(user).to be_confirmed
    end

    it "doesn't create a user from a work account's email without xms_edov" do
      expect(sign_in_with(provider: "microsoft", email_verified: nil, raw_info: { "tid" => work_tenant }).outcome).to eq(:unverified_new_email)
    end

    it "doesn't trust a work account's email without xms_edov" do
      create(:user, email: "sam@example.com")

      expect(sign_in_with(provider: "microsoft", email_verified: nil, raw_info: { "tid" => work_tenant }).outcome).to eq(:unverified_email)
    end

    it "trusts a work account's email with xms_edov" do
      user = sign_in_with(provider: "microsoft", email_verified: nil, raw_info: { "tid" => work_tenant, "xms_edov" => true }).user

      expect(user).to be_confirmed
    end
  end

  describe "when signed in" do
    let(:current_user) { create(:user, email: "priya@example.com") }

    it "connects the account" do
      sign_in_with(current_user:)

      expect(current_user.identities.sole).to have_attributes(provider: "google", uid: "123")
    end

    it "does not take an account connected to someone else" do
      sign_in_with

      expect(sign_in_with(current_user:).outcome).to eq(:taken)
    end

    it "allows one account per provider" do
      sign_in_with(current_user:)

      expect(sign_in_with(current_user:, uid: "456").outcome).to eq(:already_connected)
    end
  end
end
