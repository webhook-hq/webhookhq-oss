require "rails_helper"

# Valkey (Rails.cache) going away mustn't take ingest, the API or the app down with it: the Redis
# cache store treats a connection failure as a miss, so lookups fall through to Postgres and
# counters and rate limits skip. Points the cache at a port nothing listens on.
RSpec.describe "Valkey unavailable" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:workspace) { create(:workspace, organization:, slug: "production") }
  let(:user) { create(:user) }

  around do |example|
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::RedisCacheStore.new(url: "redis://127.0.0.1:1/0", connect_timeout: 0.1, reconnect_attempts: 0)
    example.run
  ensure
    Rails.cache = original
  end

  before { create(:membership, organization:, user:, role: "owner") }

  it "still accepts and stores webhooks" do
    endpoint = create(:endpoint, workspace:, slug: "stripe")
    host! ingest_host
    post "/acme/stripe", params: { type: "invoice.paid" }.to_json, headers: { "Content-Type" => "application/json" }

    expect([ response.status, Event.sole.endpoint_id ]).to eq([ 200, endpoint.id ])
  end

  it "answers a delayed custom response straight away, since nothing could count the delays" do
    create(:endpoint, workspace:, slug: "slow", response_status: 202, response_delay_ms: 5000)
    allow(EndpointResponse).to receive(:sleep).and_raise("waited without a count") # would answer 500
    host! ingest_host
    post "/acme/slow", params: "{}", headers: { "Content-Type" => "application/json" }

    expect([ response.status, Event.count ]).to eq([ 202, 1 ])
  end

  it "still answers the API" do
    token = create(:access_token, organization:, user:)
    host! app_host
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{token.token}" }

    expect(response.parsed_body).to include("organization" => include("slug" => "acme"))
  end

  it "still creates endpoints" do
    workspace
    host! app_host
    sign_in user
    post "/acme/production/endpoints", params: { endpoint: { name: "Stripe" } }

    expect([ response.status, workspace.endpoints.count ]).to eq([ 302, 1 ])
  end
end
