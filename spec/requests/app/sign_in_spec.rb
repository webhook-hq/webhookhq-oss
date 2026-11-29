require "rails_helper"

RSpec.describe "Sign-in" do
  let(:user) do
    build(:user, email: "priya@example.com").tap { |u| u.build_personal_organization && u.save! && u.update!(onboarding_pending: false) }
  end

  before { host! app_host }

  it "sends signed-in users to their workspace" do
    post "/sign-in", params: { user: { email: user.email, password: "correct horse battery staple" } }
    follow_redirect!

    expect(response).to redirect_to("http://#{app_host}/priya/default")
  end

  it "refuses unconfirmed accounts" do
    user.update!(confirmed_at: nil)
    post "/sign-in", params: { user: { email: user.email, password: "correct horse battery staple" } }

    expect(response).to have_http_status(:unprocessable_content).or redirect_to("http://#{app_host}/sign-in")
  end

  it "locks the account after 10 failed attempts" do
    10.times { post "/sign-in", params: { user: { email: user.email, password: "wrong password!!" } } }

    expect(user.reload).to be_access_locked
  end

  it "keeps the session cookie on the app host only" do
    post "/sign-in", params: { user: { email: user.email, password: "correct horse battery staple" } }

    expect(response.headers["Set-Cookie"].to_s).not_to match(/domain=/i)
  end
end
