require "rails_helper"

RSpec.describe PurgeEventsJob, :perform_jobs do
  let(:endpoint) { create(:endpoint) }

  it "deletes a deleted endpoint's events" do
    create_list(:event, 2, endpoint:)
    endpoint.destroy!

    expect(Event.count).to eq(0)
  end

  it "deletes an organization's events with it" do
    create(:event, endpoint:)
    endpoint.organization.destroy!

    expect(Event.count).to eq(0)
  end

  it "only purges by known columns" do
    expect { described_class.perform_now("body", "x") }.to raise_error(ArgumentError)
  end
end
