require "rails_helper"

RSpec.describe "Filtering events" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:, slug: "production"), slug: "acme-stripe") }
  let(:endpoint_path) { "/acme/production/endpoints/acme-stripe" }

  before do
    create(:membership, organization:, user: (user = create(:user)), role: "owner")
    host! app_host
    sign_in user
  end

  def event(path, **attributes) = create(:event, endpoint:, path:, **attributes)

  it "filters by event type and time" do
    event("wanted", event_type: "invoice.paid", received_at: 10.minutes.ago)
    event("too-old", event_type: "invoice.paid", received_at: 2.days.ago)
    event("other-type", event_type: "charge.refunded")
    get endpoint_path, params: { type: "invoice.paid", range: "24h" }

    expect([ response.body.include?("/wanted"), response.body.include?("/too-old"), response.body.include?("/other-type") ]).to eq([ true, false, false ])
  end

  it "searches JSON bodies with JSONPath, in the last 24 hours by default" do
    [ [ "match", Time.current ], [ "old-match", 3.days.ago ] ].each { |path, at| event(path, processed_at: nil, body: '{"data":{"customer":"cus_1"}}', received_at: at) }
    EventProcessor.process_batch
    get endpoint_path, params: { q: '$.data.customer == "cus_1"' }

    expect([ response.body.include?("/match"), response.body.include?("/old-match"), response.body ])
      .to match([ true, false, include("JSONPath searches the last 24 hours") ])
  end

  it "explains invalid JSONPath" do
    event("any")
    get endpoint_path, params: { q: "$.data[" }

    expect(response.body).to include("isn't a valid JSONPath yet")
  end

  it "keeps the filters when loading older events" do
    51.times { |i| event("e#{i}", event_type: "invoice.paid", received_at: i.minutes.ago) }
    get endpoint_path, params: { type: "invoice.paid" }

    expect(response.body).to match(/href="[^"]*before=[^"]*type=invoice.paid|href="[^"]*type=invoice.paid[^"]*before=/)
  end
end
