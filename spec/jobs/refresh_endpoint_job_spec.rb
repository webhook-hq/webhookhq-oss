require "rails_helper"

RSpec.describe RefreshEndpointJob do
  around do |example|
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    Rails.cache = original
  end

  it "batches a burst of events into one refresh" do
    expect { 5.times { described_class.schedule("endpoint-1") } }.to have_enqueued_job(described_class).exactly(:once)
  end

  it "refreshes the endpoint's open pages" do
    expect { described_class.perform_now("endpoint-1") }
      .to have_broadcasted_to("endpoint-events:endpoint-1")
  end
end
