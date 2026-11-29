require "rails_helper"

RSpec.describe "Sign-up", :perform_jobs do
  let(:params) { { user: { name: "Priya Raman", email: "priya@example.com", password: "correct horse battery staple", terms_of_service: "1" } } }

  before { host! app_host }

  it "creates the user with their own organization and a Default workspace" do
    post "/account", params: params

    expect(User.find_by(email: "priya@example.com").memberships.sole)
      .to have_attributes(role: "owner", organization: have_attributes(name: "Priya's organization", workspaces: [ have_attributes(slug: "default") ]))
  end

  it "emails a confirmation link to the app host" do
    post "/account", params: params

    expect(ActionMailer::Base.deliveries.last.body.encoded).to include("http://#{app_host}/confirmation?confirmation_token=")
  end

  it "doesn't sign the user in before they confirm their email" do
    post "/account", params: params

    expect(response).to redirect_to("http://#{app_host}/sign-in")
  end

  it "rejects passwords shorter than 12 characters" do
    post "/account", params: { user: params[:user].merge(password: "too-short") }

    expect(response).to have_http_status(:unprocessable_content)
  end

  it "asks for no terms when the operator set none" do
    get "/sign-up"
    page = response.body
    post "/account", params: { user: params[:user].except(:terms_of_service) }

    expect([ page, User.find_by!(email: "priya@example.com").consents ]).to match([ exclude("terms_of_service", "Terms"), [] ])
  end

  context "when the operator set terms", :terms do
    it "refuses a sign-up without the terms ticked" do
      post "/account", params: { user: params[:user].merge(terms_of_service: "0") }

      expect([ response.status, response.body, User.count, Consent.count ])
        .to match([ 422, include("Agree to the Terms of Service and Privacy Policy to create an account."), 0, 0 ])
    end

    it "refuses a sign-up that leaves the terms out" do
      post "/account", params: { user: params[:user].except(:terms_of_service) }

      expect([ response.status, User.count ]).to eq([ 422, 0 ])
    end

    it "records the terms consent with the wording, the documents' URLs and where it came from" do
      post "/account", params:, headers: { "User-Agent" => "Mozilla/5.0 (Test)" }

      expect(User.find_by!(email: "priya@example.com").consents.sole).to have_attributes(
        kind: "terms", text: "I agree to the Terms of Service and Privacy Policy.",
        documents: { "terms" => TermsHelpers::TERMS_URL, "privacy" => TermsHelpers::PRIVACY_URL },
        ip_address: "127.0.0.1", user_agent: "Mozilla/5.0 (Test)", request_id: be_present, accepted_at: be_within(1.minute).of(Time.current))
    end

    it "shows the terms box with links to the documents, in the form and the footer" do
      get "/sign-up"

      expect(response.body).to include('name="user[terms_of_service]"', %(href="#{TermsHelpers::TERMS_URL}"), %(href="#{TermsHelpers::PRIVACY_URL}"), ">Terms</a>")
    end

    it "names only the terms when no privacy policy is set" do
      set_terms(privacy: nil)
      post "/account", params: { user: params[:user].merge(terms_of_service: "0") }

      expect(response.body).to include("Agree to the Terms of Service to create an account.").and(exclude("Privacy"))
    end
  end

  it "creates nothing when the sign-up is invalid" do
    expect { post "/account", params: { user: params[:user].merge(name: "") } }.not_to change(Organization, :count)
  end
end
