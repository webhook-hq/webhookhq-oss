require "rails_helper"

RSpec.describe Event, ".search" do
  let(:endpoint) { create(:endpoint) }
  let!(:paid) { create(:event, endpoint:, event_type: "invoice.paid", path: "stripe", body: '{"customer":"cus_Q8x2LmN"}') }
  let!(:push) { create(:event, endpoint:, event_type: "push", path: "github", body: '{"ref":"main"}') }

  it "finds events by short id" do
    expect(described_class.search(paid.short_id)).to eq([ paid ])
  end

  it "finds events by type, ignoring case" do
    expect(described_class.search("INVOICE")).to eq([ paid ])
  end

  it "finds events by path" do
    expect(described_class.search("github")).to eq([ push ])
  end

  it "finds events by exact text in the body" do
    expect(described_class.search("cus_Q8x2LmN")).to eq([ paid ])
  end

  it "treats LIKE wildcards literally" do
    expect(described_class.search("%")).to be_empty
  end

  it "returns everything for an empty query" do
    expect(described_class.search(" ").count).to eq(2)
  end
end
