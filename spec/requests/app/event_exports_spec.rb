require "rails_helper"

RSpec.describe "Exporting events" do
  let(:organization) { create(:organization, slug: "acme") }
  let!(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:, slug: "production"), slug: "stripe") }
  let(:export_path) { "/acme/production/endpoints/stripe/events/export" }

  before do
    create(:membership, organization:, user: (user = create(:user)), role: "owner")
    host! app_host
    sign_in user
  end

  it "downloads filtered events as CSV" do
    create(:event, endpoint:, event_type: "invoice.paid")
    create(:event, endpoint:, event_type: "charge.refunded")
    get "#{export_path}.csv", params: { type: "invoice.paid" }

    expect([ response.headers["Content-Disposition"], CSV.parse(response.body, headers: true).map { |row| [ row["event_type"], row["body"] ] } ])
      .to match([ start_with("attachment"), [ [ "invoice.paid", include("4900") ] ] ])
  end

  it "downloads events as JSON, across batches" do
    stub_const("EventExport::BATCH_SIZE", 2)
    5.times { |i| create(:event, endpoint:, received_at: i.minutes.ago) }
    get "#{export_path}.json"

    expect(JSON.parse(response.body).pluck("id").uniq.size).to eq(5)
  end
end
