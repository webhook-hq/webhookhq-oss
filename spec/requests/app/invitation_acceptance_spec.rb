require "rails_helper"

RSpec.describe "Accepting an invitation", :perform_jobs do
  let(:organization) { create(:organization, slug: "acme", name: "Acme") }
  let!(:invitation) { create(:invitation, organization:, email: "sam@example.com", role: "admin") }
  let(:invitation_path) { "/invitation?token=#{invitation.token}" }

  before do
    create(:workspace, organization:, slug: "default")
    host! app_host
  end

  it "shows the invitation to a signed-out visitor" do
    get invitation_path

    expect(response.body).to include("Join Acme", "sam@example.com")
  end

  it "rejects an unknown token" do
    get "/invitation?token=nope"

    expect(response).to have_http_status(:not_found)
  end

  it "rejects an expired invitation" do
    travel 8.days
    get invitation_path

    expect(response).to have_http_status(:not_found)
  end

  it "keeps the token out of the request log" do
    env = Rack::MockRequest.env_for(invitation_path, "action_dispatch.parameter_filter" => Rails.application.config.filter_parameters)

    expect(ActionDispatch::Request.new(env).filtered_path).to eq("/invitation?token=[FILTERED]")
  end

  it "adds a signed-in user with the invited email" do
    user = create(:user, email: "sam@example.com")
    sign_in user
    post "/invitation/accept?token=#{invitation.token}"

    expect(user.memberships.sole).to have_attributes(organization:, role: "admin")
  end

  it "refuses a signed-in user with another email" do
    sign_in create(:user, email: "eve@example.com")
    post "/invitation/accept?token=#{invitation.token}"

    expect(organization.memberships).to be_empty
  end

  it "lets the invited user decline" do
    sign_in create(:user, email: "sam@example.com")
    delete invitation_path

    expect(Invitation.exists?(invitation.id)).to be(false)
  end

  it "returns to the invitation after signing in" do
    create(:user, email: "sam@example.com", password: "correct horse battery staple")
    get invitation_path
    post "/sign-in", params: { user: { email: "sam@example.com", password: "correct horse battery staple" } }

    expect(response).to redirect_to("http://#{app_host}#{invitation_path}")
  end

  describe "signing up from the invitation" do
    let(:params) { { user: { name: "Sam Lee", email: "sam@example.com", password: "correct horse battery staple", terms_of_service: "1" } } }

    before { get invitation_path }

    it "prefills the invited email" do
      get "/sign-up"

      expect(response.body).to include('value="sam@example.com"')
    end

    it "skips confirmation and creates no organization of its own" do
      post "/account", params: params

      expect(User.find_by(email: "sam@example.com")).to have_attributes(confirmed?: true, organizations: be_empty)
    end

    it "signs the user in and returns to the invitation" do
      post "/account", params: params

      expect(response).to redirect_to("http://#{app_host}#{invitation_path}")
    end

    it "treats a different email as a normal sign-up" do
      post "/account", params: { user: params[:user].merge(email: "other@example.com") }

      expect(User.find_by(email: "other@example.com"))
        .to have_attributes(confirmed?: false, organizations: [ have_attributes(name: "Sam's organization") ])
    end
  end
end
