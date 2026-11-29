require "rails_helper"

RSpec.describe "Signed test events" do
  let(:organization) { create(:organization, slug: "acme") }
  let!(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:, slug: "production"), slug: "shop") }
  let(:path) { "/acme/production/endpoints/shop/test-events" }

  before do
    create(:membership, organization:, user: (user = create(:user)), role: "owner")
    host! app_host
    sign_in user
  end

  def send_test(**attributes)
    post path, params: { test_event: { provider: "shopify", event_type: "orders/paid", secret: "shpss_key", body: TestEvents.body("shopify", "orders/paid"),
                                       target: "url", url: "https://staging.example.com/webhooks", **attributes } }
  end

  it "offers samples for each provider" do
    get "#{path}/new", params: { provider: "github", event_type: "pull_request.opened" }

    expect(response.body).to include("GitHub pull_request.opened", "Verify webhook signatures")
  end

  it "sends a sample signed with the secret, and records it as a test event" do
    stub_request(:post, "https://staging.example.com/webhooks")
    perform_enqueued_jobs { send_test }
    event = Event.sole

    expect([ Signatures.verify("shopify", "shpss_key", event.headers, event.body, event.received_at).status, event.event_type,
             event.headers["X-Webhookhq-Test"], Delivery.sole.state ]).to eq([ :valid, "orders/paid", "Signed test event", "succeeded" ])
  end

  it "sends what it stored, signature included" do
    stub_request(:post, "https://staging.example.com/webhooks")
    perform_enqueued_jobs { send_test }

    expect(a_request(:post, "https://staging.example.com/webhooks").with(body: Event.sole.body, headers: { "X-Shopify-Hmac-Sha256" => Event.sole.headers["X-Shopify-Hmac-Sha256"] }))
      .to have_been_made
  end

  it "signs with the endpoint's saved secret when none is given" do
    endpoint.update!(signature_scheme: "shopify", signing_secret: "shpss_saved")
    stub_request(:post, "https://staging.example.com/webhooks")
    send_test(secret: "")

    expect(Signatures.verify("shopify", "shpss_saved", Event.sole.headers, Event.sole.body, Event.sole.received_at).status).to eq(:valid)
  end

  it "needs a secret" do
    send_test(secret: "")

    expect([ response.status, response.body ]).to match([ 422, include("Secret is needed to sign it") ])
  end
end
