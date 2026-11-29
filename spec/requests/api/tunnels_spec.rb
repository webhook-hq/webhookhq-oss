require "rails_helper"

RSpec.describe "API: tunnels" do
  let(:organization) { create(:organization, slug: "acme") }
  let!(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:)) }
  let(:token) { create(:access_token, organization:) }

  before { host! app_host }

  def api(method, path, **params) = public_send(method, "/api/v1#{path}", params:, headers: { "Authorization" => "Bearer #{token.token}" }, as: :json)

  it "opens a tunnel and says how to connect" do
    api :post, "/tunnels", endpoint: endpoint.slug, target: "http://localhost:3000", name: "priya-mbp"

    expect(response.parsed_body["tunnel"]).to include("cable_url" => end_with("/cable"), "cable_origin" => start_with("http"),
                                                      "endpoint" => include("url" => end_with("/acme/#{endpoint.slug}")))
  end

  it "opens as many tunnels as are asked for" do
    2.times { api :post, "/tunnels", endpoint: endpoint.slug, target: "http://localhost:3000" }

    expect([ response.status, organization.tunnels.open.count ]).to eq([ 201, 2 ])
  end

  it "names the endpoint it couldn't find" do
    api :post, "/tunnels", endpoint: "strpe", target: "http://localhost:3000"

    expect([ response.status, response.parsed_body["message"] ]).to eq([ 404, "No endpoint strpe in acme, or this token can't see it. Use the last part of the endpoint's URL." ])
  end

  it "finds an event by its short id" do
    event = create(:event, endpoint:)
    api :get, "/events/#{event.short_id}"

    expect(response.parsed_body["event"]["id"]).to eq(event.id)
  end

  it "lets the CLI fetch a single event to replay" do
    event = create(:event, endpoint:)
    api :get, "/events/#{event.id}"

    expect(response.parsed_body["event"]["id"]).to eq(event.id)
  end
end
