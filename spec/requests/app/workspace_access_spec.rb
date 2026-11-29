require "rails_helper"

# Every member opens every workspace and changes its endpoints; owners and admins also change
# the workspaces themselves.
RSpec.describe "Workspace access" do
  let(:organization) { create(:organization, slug: "acme") }
  let!(:production) { create(:workspace, organization:, slug: "production", name: "Production") }
  let(:user) { create(:user) }

  before do
    create(:membership, organization:, user:, role: "member")
    host! app_host
    sign_in user
  end

  it "lets members open every workspace" do
    create(:workspace, organization:, slug: "qa", name: "QA zone")
    get "/acme/settings/workspaces"

    expect(response.body).to include("Production", "QA zone")
  end

  it "lets members create endpoints" do
    post "/acme/production/endpoints", params: { endpoint: { name: "Stripe" } }

    expect(production.endpoints.count).to eq(1)
  end

  it "keeps members out of a workspace's settings" do
    patch "/acme/settings/workspaces/production", params: { workspace: { name: "Prod", slug: "production" } }

    expect([ response, production.reload.name ]).to match([ redirect_to("http://#{app_host}/acme"), "Production" ])
  end

  it "lets admins change a workspace's settings" do
    Membership.find_by!(user:).update!(role: "admin")
    patch "/acme/settings/workspaces/production", params: { workspace: { name: "Prod", slug: "production" } }

    expect(production.reload.name).to eq("Prod")
  end

  it "keeps other organizations' workspaces a 404" do
    create(:workspace, organization: create(:organization, slug: "other"), slug: "production")
    get "/other/production"

    expect(response).to have_http_status(:not_found)
  end
end
