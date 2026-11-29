require "rails_helper"

RSpec.describe EventPartitions do
  let(:endpoint) { create(:endpoint) }

  def insert_event(at) = Event.insert!({ organization_id: endpoint.organization_id, endpoint_id: endpoint.id, http_method: "POST", received_at: at })
  def rows_in(table) = Event.connection.select_value("SELECT count(*) FROM #{table}")

  it "has today's partition, so events don't land in the default one" do
    insert_event(Time.current)

    expect(rows_in("events_default")).to eq(0)
  end

  it "creates partitions idempotently" do
    expect { described_class.ensure! }.not_to raise_error
  end

  describe "a day whose rows landed in the default partition" do
    let(:day) { Date.current + 30 }

    after { described_class.drop(day) }

    it "moves them into the day's new partition" do
      insert_event(day.beginning_of_day + 1.hour)
      described_class.create(day)

      expect([ rows_in("events_default"), rows_in(described_class.name(day)) ]).to eq([ 0, 1 ])
    end
  end
end
