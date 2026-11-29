require "rails_helper"

RSpec.describe Event do
  let(:endpoint) { create(:endpoint) }

  def event(**attributes) = create(:event, endpoint:, **attributes)
  def processed(**attributes) = event(processed_at: nil, **attributes).tap { EventProcessor.process_batch }.reload

  describe "JSONPath" do
    let!(:paid) { processed(body: '{"data":{"object":{"customer":"cus_Q8x2LmN","amount":4900}}}') }
    let!(:other) { processed(body: '{"data":{"object":{"customer":"cus_other","amount":100}}}') }

    before { processed(body: "From=%2B1555&Body=Hi", content_type: "application/x-www-form-urlencoded") }

    it "matches a predicate" do
      expect(described_class.matching_jsonpath('$.data.object.customer == "cus_Q8x2LmN"')).to eq([ paid ])
    end

    it "matches comparisons" do
      expect(described_class.matching_jsonpath("$.data.object.amount > 1000")).to eq([ paid ])
    end

    it "matches a path that finds a value, skipping bodies that aren't JSON" do
      expect(described_class.matching_jsonpath("$.data.object.customer")).to contain_exactly(paid, other)
    end

    it "tells valid from invalid expressions" do
      expect([ described_class.valid_jsonpath?("$.data.amount > 5"), described_class.valid_jsonpath?("$.data[") ]).to eq([ true, false ])
    end
  end

  it "marks JSON bodies Postgres can read" do
    json, form, nul = [ '{"a":1}', "a=1", '{"a":"\\u0000"}' ].map { |body| processed(body:) }

    expect([ json, form, nul ].map(&:json_body)).to eq([ true, false, false ])
  end

  it "filters by delivery state" do
    destination = create(:destination, endpoint:)
    failed, delivered = %w[failed succeeded].map do |state|
      event.tap { |e| Delivery.create!(event_id: e.id, received_at: e.received_at, destination:, endpoint_id: endpoint.id, organization_id: endpoint.organization_id, state:) }
    end

    expect(%w[failed delivered pending].map { |state| described_class.delivery_state(state).to_a }).to eq([ [ failed ], [ delivered ], [] ])
  end

  it "filters by time range" do
    recent = event(received_at: 30.minutes.ago)
    event(received_at: 2.hours.ago)

    expect(described_class.received_within("1h")).to eq([ recent ])
  end

  it "lists recent event types for menus" do
    %w[invoice.paid charge.refunded invoice.paid].each { |type| event(event_type: type) }

    expect(described_class.recent_values(endpoint.id, :event_type)).to eq(%w[charge.refunded invoice.paid])
  end
end
