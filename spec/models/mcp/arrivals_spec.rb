require "rails_helper"

RSpec.describe Mcp::Arrivals do
  let(:endpoint) { create(:endpoint) }
  let(:other_endpoint) { create(:endpoint) }
  let(:far) { described_class.monotonic + 5 }

  def waiter(endpoint, type: nil, from: 1.minute.ago)
    described_class::Waiter.new(endpoint.id, from, type, nil, Concurrent::Event.new)
  end

  before { described_class.instance_variable_set(:@polled_at, -Float::INFINITY) }

  def event_queries
    queries = []
    counter = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('"events"') }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { yield }
    queries.size
  end

  describe ".first" do
    let!(:paid) { create(:event, endpoint:, event_type: "invoice.paid", received_at: 30.seconds.ago, processed_at: Time.current) }
    let(:waiters) { [ waiter(endpoint, type: "invoice.paid"), waiter(other_endpoint), waiter(endpoint, type: "invoice.voided") ] }

    before do
      create(:event, endpoint:, event_type: "invoice.paid", received_at: 20.seconds.ago, processed_at: Time.current)
      create(:event, endpoint: other_endpoint, received_at: 10.seconds.ago, processed_at: nil)
    end

    it "finds each waiter's first processed webhook" do
      expect(described_class.first(waiters)).to eq(0 => paid.id)
    end

    it "checks for every waiter in one query" do
      expect(event_queries { described_class.first(waiters) }).to eq(1)
    end
  end

  describe ".poll" do
    after { described_class.instance_variable_get(:@waiters).clear }

    it "wakes the waiters whose webhook arrived and leaves the others waiting" do
      event = create(:event, endpoint:, processed_at: Time.current)
      waiters = [ waiter(endpoint), waiter(other_endpoint) ].each { described_class.send(:join, it) }
      described_class.poll

      expect(waiters.map { [ it.event_id, it.woken.set? ] }).to eq([ [ event.id, true ], [ nil, false ] ])
    end

    it "checks at most once a second for the whole process" do
      described_class.send(:join, waiter(endpoint))

      expect(event_queries { 3.times { described_class.poll } }).to eq(1)
    end
  end

  describe ".wait" do
    it "returns the webhook once a check finds it" do
      stub_const("#{described_class}::POLL_INTERVAL", 0)
      event = nil
      allow(described_class).to receive(:pause) { event ||= create(:event, endpoint:, processed_at: Time.current) }
      arrival = described_class.wait(endpoint_id: endpoint.id, from: 1.minute.ago, type: nil, deadline: far)

      expect(arrival).to have_attributes(event:, waited: true)
    end

    it "checks once without waiting when the process's waiting slots are taken" do
      stub_const("#{described_class}::WAITS_PER_PROCESS", 0)
      event = create(:event, endpoint:, processed_at: Time.current)

      expect(described_class.wait(endpoint_id: endpoint.id, from: 1.minute.ago, type: nil, deadline: far)).to have_attributes(event:, waited: false)
    end

    it "gives its slot back, also when it fails" do
      allow(described_class).to receive(:poll).and_raise(Timeout::Error)
      waiting = described_class.instance_variable_get(:@waiters)

      expect { described_class.wait(endpoint_id: endpoint.id, from: Time.current, type: nil, deadline: far) }
        .to raise_error(Timeout::Error).and(not_change(waiting, :size))
    end

    context "when a check fails" do
      before do
        allow(Event).to receive(:with_connection).and_raise(ActiveRecord::ConnectionNotEstablished)
        allow(described_class).to receive(:monotonic).and_return(0, 0, 0, 100)
        allow(Rails.logger).to receive(:warn)
      end

      it "keeps waiting until the deadline" do
        expect(described_class.wait(endpoint_id: endpoint.id, from: Time.current, type: nil, deadline: 5)).to have_attributes(event: nil, waited: true)
      end

      it "says so in the log" do
        described_class.wait(endpoint_id: endpoint.id, from: Time.current, type: nil, deadline: 5)

        expect(Rails.logger).to have_received(:warn).with(include("MCP arrivals check failed error=ActiveRecord::ConnectionNotEstablished"))
      end
    end

    it "stops when the deadline passes" do
      allow(described_class).to receive(:pause)
      allow(described_class).to receive(:monotonic).and_return(0, 0, 0, 100)

      expect(described_class.wait(endpoint_id: endpoint.id, from: Time.current, type: nil, deadline: 5)).to have_attributes(event: nil, waited: true)
    end
  end
end
