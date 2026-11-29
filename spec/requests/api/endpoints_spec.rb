require "rails_helper"

RSpec.describe "API: endpoints" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:workspace) { create(:workspace, organization:, slug: "production") }
  let!(:endpoint) { create(:endpoint, workspace:, name: "Stripe", slug: "stripe") }
  let(:token) { create(:access_token, organization:) } # a service token

  before { host! app_host }

  def api(method, path, **params) = public_send(method, "/api/v1#{path}", params:, headers: { "Authorization" => "Bearer #{token.token}" }, as: :json)

  it "lists endpoints" do
    api :get, "/endpoints"

    expect(response.parsed_body["endpoints"].sole).to include("slug" => "stripe", "workspace" => "production", "url" => end_with("/acme/stripe"))
  end

  it "creates an endpoint in a workspace" do
    api :post, "/endpoints", workspace: "production", name: "GitHub", slug: "github"

    expect([ response.status, workspace.endpoints.find_by(slug: "github")&.name ]).to eq([ 201, "GitHub" ])
  end

  describe "with a personal token" do
    let(:token) { create(:access_token, organization:, user: create(:membership, organization:, role: "owner").user) }

    it "doesn't log the caller's own membership as the member an action changed" do
      lines = capture_log { api :post, "/endpoints", workspace: "production", name: "GitHub" }

      expect(lines.grep(/\[AUDIT\]/).sole).to include("actor=token:#{token.id}").and(exclude("member_id"))
    end
  end

  it "explains invalid input" do
    api :post, "/endpoints", workspace: "production", name: ""

    expect([ response.status, response.parsed_body["error"] ]).to eq([ 422, "invalid" ])
  end

  it "renames and deletes an endpoint" do
    api :patch, "/endpoints/stripe", name: "Stripe live"
    renamed = endpoint.reload.name
    api :delete, "/endpoints/stripe"

    expect([ renamed, Endpoint.exists?(endpoint.id) ]).to eq([ "Stripe live", false ])
  end

  describe "a personal token" do
    let(:membership) { create(:membership, organization:, role: "member") }
    let(:token) { create(:access_token, organization:, user: membership.user) }

    it "sees every workspace of the organization" do
      api :get, "/endpoints"

      expect(response.parsed_body["endpoints"].pluck("slug")).to eq([ "stripe" ])
    end

    it "changes endpoints like its member can" do
      api :delete, "/endpoints/stripe"

      expect([ response.status, Endpoint.exists?(endpoint.id) ]).to eq([ 204, false ])
    end
  end

  it "doesn't reach another organization's endpoints" do
    create(:endpoint, workspace: create(:workspace, organization: create(:organization)), slug: "theirs")
    api :get, "/endpoints/theirs"

    expect(response).to have_http_status(:not_found)
  end
end
