require "rails_helper"

RSpec.describe "GET /api/v1/me" do
  let(:organization) { create(:organization, slug: "acme", name: "Acme") }
  let(:user) { create(:user, name: "Priya Raman") }
  let(:token) { create(:access_token, organization:, user:, name: "MacBook") }

  before do
    create(:membership, organization:, user:)
    host! app_host
  end

  it "describes the token's owner" do
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{token.token}" }

    expect(response.parsed_body).to include("organization" => { "name" => "Acme", "slug" => "acme" },
                                            "user" => include("name" => "Priya Raman"), "token" => include("type" => "personal"))
  end

  it "rejects a missing token" do
    get "/api/v1/me"

    expect(response).to have_http_status(:unauthorized)
  end

  it "puts the request id in errors, so it can be quoted to support" do
    get "/api/v1/me"

    expect(response.parsed_body).to eq("error" => "invalid_token", "message" => "Missing, expired or revoked access token.",
                                       "request_id" => response.headers["X-Request-Id"])
  end

  it "rejects a revoked token" do
    raw = token.token
    token.destroy!
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{raw}" }

    expect(response).to have_http_status(:unauthorized)
  end

  it "sets no session cookie" do
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{token.token}" }

    expect(response.headers["Set-Cookie"]).to be_nil
  end
end
