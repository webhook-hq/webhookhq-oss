require "rails_helper"

RSpec.describe "Onboarding", :perform_jobs do
  let(:user) { build(:user, email: "priya@acme.com").tap { |u| u.build_personal_organization && u.save! } }

  before do
    host! app_host
    sign_in user
  end

  it "comes first after signing up" do
    get "/"

    expect(response).to redirect_to("http://#{app_host}/setup")
  end

  it "suggests the organization name" do
    get "/setup"

    expect(response.body).to include('value="Acme"')
  end

  it "opens the workspace when done" do
    patch "/setup", params: { onboarding: { organization_name: "Acme" } }

    expect(response).to redirect_to("http://#{app_host}/acme/default")
  end

  it "emails the invited teammates" do
    patch "/setup", params: { onboarding: { organization_name: "Acme", invite_emails: "sam@acme.com" } }

    expect(ActionMailer::Base.deliveries.map(&:to)).to include([ "sam@acme.com" ])
  end

  it "can be skipped" do
    post "/setup/skip"

    expect(user.reload.onboarding_pending).to be(false)
  end

  it "isn't shown to users who joined from an invitation" do
    invited = create(:user)
    sign_in invited
    get "/setup"

    expect(response).to redirect_to("http://#{app_host}/")
  end
end
