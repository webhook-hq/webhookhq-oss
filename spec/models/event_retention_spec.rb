require "rails_helper"

RSpec.describe EventRetention do
  let(:endpoint) { create(:endpoint) }

  def event(days_ago) = create(:event, endpoint:, received_at: days_ago.days.ago)

  it "keeps events for WHQ_RETENTION_DAYS, 30 days by default" do
    expect(described_class.days).to eq(30)
  end

  it "deletes events and their deliveries past the retention" do
    kept, old = event(29), event(31)
    delivery = Delivery.create!(event_id: old.id, received_at: old.received_at, endpoint_id: endpoint.id, organization_id: endpoint.organization_id,
                                destination: create(:destination, endpoint:), state: "succeeded")
    described_class.run

    expect([ Event.exists?(kept.id), Event.exists?(old.id), Delivery.exists?(delivery.id) ]).to eq([ true, false, false ])
  end

  it "follows a longer retention" do
    allow(described_class).to receive(:days).and_return(90)
    recent = event(60)
    described_class.run

    expect(Event.exists?(recent.id)).to be(true)
  end

  it "drops whole partitions past the retention" do
    EventPartitions.create(old_day = Date.current - 40)
    described_class.run

    expect(EventPartitions.before(Date.current - 30)).not_to include(old_day)
  ensure
    EventPartitions.drop(old_day)
  end
end
