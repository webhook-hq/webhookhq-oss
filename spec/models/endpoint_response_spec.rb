require "rails_helper"

# Delays hold one of the web server's few threads, so they're capped per process (in memory),
# per organization and per endpoint (Valkey), and skipped when Valkey can't count.
RSpec.describe EndpointResponse do
  let(:endpoint) { { id: "endpoint-1", organization_id: "organization-1" } }
  let(:slept) { [] }

  around do |example|
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    Rails.cache = original
    EndpointResponse::PROCESS_DELAYS.value = 0
  end

  before { allow(described_class).to receive(:sleep) { |seconds| slept << seconds } }

  def waiting(key) = Rails.cache.read("response-delays/#{key}", raw: true).to_i

  def other(name) = { id: "endpoint-#{name}", organization_id: "organization-#{name}" }

  describe ".delay" do
    it "waits the delay, capped at five seconds, and gives its slots back" do
      results = [ described_class.delay(endpoint, 1500), described_class.delay(endpoint, 60_000) ]

      expect([ results, slept, EndpointResponse::PROCESS_DELAYS.value, waiting("endpoint-1"), waiting("organizations/organization-1") ])
        .to eq([ %w[waited waited], [ 1.5, 5.0 ], 0, 0, 0 ])
    end

    it "does nothing without a delay" do
      expect([ described_class.delay(endpoint, 0), slept ]).to eq([ nil, [] ])
    end

    describe "with MAX_PROCESS_DELAYS replies of this process waiting" do
      let(:gate) { Queue.new }
      let(:asleep) { Queue.new }
      let!(:threads) do
        allow(described_class).to receive(:sleep) { asleep << true and gate.pop(timeout: 2) }
        Array.new(EndpointResponse::MAX_PROCESS_DELAYS) { |n| Thread.new { described_class.delay(other(n), 5000) } }
          .tap { EndpointResponse::MAX_PROCESS_DELAYS.times { asleep.pop } }
      end

      it "answers straight away, whichever endpoint and organization it's for, and frees the slots after" do
        result = described_class.delay(other("unrelated"), 5000)
        EndpointResponse::MAX_PROCESS_DELAYS.times { gate << true }

        expect([ result, threads.map(&:value).uniq, EndpointResponse::PROCESS_DELAYS.value ]).to eq([ "skipped", [ "waited" ], 0 ])
      end
    end

    it "answers straight away once the organization has MAX_ORGANIZATION_DELAYS waiting (across processes), but not other organizations" do
      Rails.cache.write("response-delays/organizations/organization-1", EndpointResponse::MAX_ORGANIZATION_DELAYS, raw: true)
      results = [ described_class.delay(endpoint, 1000), described_class.delay(other(2), 1000) ]

      expect([ results, slept, waiting("organizations/organization-1") ]).to eq([ %w[skipped waited], [ 1.0 ], EndpointResponse::MAX_ORGANIZATION_DELAYS ])
    end

    it "answers straight away once the endpoint has MAX_ENDPOINT_DELAYS waiting, giving the organization's slot back" do
      Rails.cache.write("response-delays/endpoint-1", EndpointResponse::MAX_ENDPOINT_DELAYS, raw: true)

      expect([ described_class.delay(endpoint, 1000), slept, waiting("organizations/organization-1") ]).to eq([ "skipped", [], 0 ])
    end

    it "fails closed when Valkey can't count: no delay rather than an unbounded one" do
      allow(Rails.cache).to receive(:increment).and_return(nil)

      expect([ described_class.delay(endpoint, 1000), slept, EndpointResponse::PROCESS_DELAYS.value ]).to eq([ "skipped", [], 0 ])
    end
  end
end
