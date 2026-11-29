require "rails_helper"

RSpec.describe EventProcessor do
  let(:endpoint) { create(:endpoint) }

  def unprocessed(**attributes) = create(:event, endpoint:, processed_at: nil, **attributes)

  it "summarizes unprocessed events and marks them processed" do
    event = unprocessed

    described_class.process_batch

    expect(event.reload).to have_attributes(event_type: "invoice.paid", source: "Stripe", processed_at: be_present)
  end

  it "stores types with quotes, commas and braces as sent" do
    event = unprocessed(headers: {}, body: { type: %q(a "b", {c}\\ NULL) }.to_json)
    described_class.process_batch

    expect(event.reload.event_type).to eq(%q(a "b", {c}\\ NULL))
  end

  it "processes each event once" do
    unprocessed

    expect(Array.new(3) { described_class.process_batch }).to eq([ 1, 0, 0 ])
  end

  it "doesn't get stuck on events of an organization deleted since" do
    build(:event, endpoint:, processed_at: nil, organization_id: SecureRandom.uuid).save!(validate: false)

    expect([ described_class.process_batch, Event.where(processed_at: nil).count ]).to eq([ 1, 0 ])
  end

  it "tells open pages to refresh" do
    unprocessed

    expect { described_class.process_batch }.to have_enqueued_job(RefreshEndpointJob).with(endpoint.id)
  end
end
