require "rails_helper"

RSpec.describe "API: events" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:), slug: "ci-run-4821") }
  let(:token) { create(:access_token, organization:) }

  before { host! app_host }

  def api(path, **params) = get("/api/v1#{path}", params:, headers: { "Authorization" => "Bearer #{token.token}" })
  def json = response.parsed_body

  it "lists an endpoint's events, newest first, without bodies" do
    older = create(:event, endpoint:, event_type: "push", received_at: 2.minutes.ago)
    newer = create(:event, endpoint:, event_type: "pull_request", received_at: 1.minute.ago)
    api "/events", endpoint: "ci-run-4821"

    expect([ json["events"].pluck("id"), json["events"].first.key?("body"), json["has_more"] ]).to eq([ [ newer.id, older.id ], false, false ])
  end

  it "filters and pages back" do
    3.times { |i| create(:event, endpoint:, event_type: "push", received_at: i.minutes.ago) }
    create(:event, endpoint:, event_type: "ping")
    api "/events", endpoint: "ci-run-4821", type: "push", limit: 2
    api "/events", endpoint: "ci-run-4821", type: "push", limit: 2, before: json["next_before"]

    expect([ json["events"].size, json["has_more"] ]).to eq([ 1, false ])
  end

  it "shows one event with its body and deliveries" do
    event = create(:event, endpoint:)
    api "/events/#{event.id}"

    expect(json["event"]).to include("body" => include("invoice.paid"), "body_encoding" => "text", "deliveries" => [])
  end

  it "returns 404 for ids it can't see or that aren't ids" do
    other = create(:event)
    statuses = [ "/events/#{other.id}", "/events/not-an-id" ].map { |path| api(path) && response.status }

    expect(statuses).to eq([ 404, 404 ])
  end

  it "lists events, for the CLI" do
    create(:event, endpoint:)
    api "/events", endpoint: "ci-run-4821"

    expect([ response.status, json["events"].size ]).to eq([ 200, 1 ])
  end
end
