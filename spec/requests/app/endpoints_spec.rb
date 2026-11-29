require "rails_helper"

RSpec.describe "Endpoints" do
  let(:organization) { create(:organization, slug: "acme") }
  let!(:workspace) { create(:workspace, organization:, slug: "production") }
  let(:user) { create(:user) }
  let(:base) { "/acme/production/endpoints" }

  before do
    create(:membership, organization:, user:, role: "member")
    host! app_host
    sign_in user
  end

  it "creates an endpoint with a random URL" do
    post base, params: { endpoint: { name: "Stripe" } }

    expect(workspace.endpoints.sole).to have_attributes(name: "Stripe", created_by: user, slug: match(/\A[a-z0-9]{10}\z/))
  end

  it "creates one with a custom slug" do
    post base, params: { endpoint: { name: "Stripe", slug: "acme-stripe" } }

    expect(response).to redirect_to("http://#{app_host}#{base}/acme-stripe")
  end

  it "shows the URL to send to" do
    endpoint = create(:endpoint, workspace:)
    get "#{base}/#{endpoint.slug}"

    expect(response.body).to include(endpoint.url)
  end

  it "filters to webhooks without a recognised sender with Other" do
    endpoint = create(:endpoint, workspace:)
    [ [ "Stripe", "from.stripe" ], [ nil, "from.own.system" ] ].each { |source, type| create(:event, endpoint:, source:, event_type: type) }
    get "#{base}/#{endpoint.slug}", params: { source: "other" }

    listed = Nokogiri::HTML(response.body).at_css("turbo-frame#events-list").text

    expect([ listed, response.body ]).to match([ include("from.own.system").and(exclude("from.stripe")), include("Other (no known sender)") ])
  end

  it "shows the URL as locked once webhooks have arrived" do
    endpoint = create(:endpoint, workspace:)
    create(:event, endpoint:)
    get "#{base}/#{endpoint.slug}/edit"

    expect(response.body).to include("Locked: webhooks have arrived")
  end

  it "ignores a slug change once the URL is locked" do
    endpoint = create(:endpoint, workspace:, slug: "stripe")
    create(:event, endpoint:)
    patch "#{base}/stripe", params: { endpoint: { name: "Stripe", slug: "other" } }

    expect(endpoint.reload.slug).to eq("stripe")
  end

  it "shows each endpoint's recent activity on the workspace page" do
    endpoint = create(:endpoint, workspace:)
    create_list(:event, 2, endpoint:)
    get "/acme/production"

    expect(response.body).to include("2 events</strong> in the last 24 h")
  end

  it "deletes an endpoint" do
    endpoint = create(:endpoint, workspace:)
    delete "#{base}/#{endpoint.slug}"

    expect(Endpoint.exists?(endpoint.id)).to be(false)
  end

  it "keeps other organizations' endpoints out of reach" do
    other = create(:endpoint, workspace: create(:workspace, organization: create(:organization)))
    get "#{base}/#{other.slug}"

    expect(response).to have_http_status(:not_found)
  end
end
