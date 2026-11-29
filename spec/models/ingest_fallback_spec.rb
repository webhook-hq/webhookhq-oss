require "rails_helper"

RSpec.describe IngestFallback do
  let(:spool) { Pathname(Dir.mktmpdir) }
  let(:endpoint) { create(:endpoint) }

  before { allow(described_class).to receive(:directory).and_return(spool) }

  after { FileUtils.rm_rf(spool) }

  def attributes(body: '{"type":"invoice.paid"}')
    { id: SecureRandom.uuid, received_at: Time.current, organization_id: endpoint.organization_id, workspace_id: endpoint.workspace_id,
      endpoint_id: endpoint.id, http_method: "POST", path: "", query_string: "", headers: { "Content-Type" => "application/json" },
      content_type: "application/json", body:, body_size: body.to_s.bytesize, source_ip: "203.0.113.9", request_id: SecureRandom.uuid }
  end

  def replayed
    list = []
    described_class.replay { list << it.slice(:id, :body, :received_at) }
    list
  end

  describe ".store" do
    it "spools the webhook" do
      expect([ described_class.store(attributes), spool.glob("*.json").size ]).to eq([ { fallback: "spool" }, 1 ])
    end

    it "says the webhook was lost, and why, when the disk is full, without raising" do
      allow(File).to receive(:binwrite).and_raise(Errno::ENOSPC)

      expect(described_class.store(attributes)).to eq(fallback: "lost", spool_error: "Errno::ENOSPC")
    end

    it "says the webhook was lost when it can't be encoded, without raising" do
      expect(described_class.store(attributes.merge(path: "caf\xE9".b))).to eq(fallback: "lost", spool_error: "JSON::GeneratorError")
    end

    it "writes whole files only, so a replay never reads half a one" do
      allow(File).to receive(:rename).and_raise(Errno::ENOSPC)
      described_class.store(attributes)

      expect(replayed).to eq([])
    end
  end

  describe ".spool_writable?" do
    it "is true for a directory the app can write" do
      expect(described_class.spool_writable?).to be(true)
    end

    it "is false when the spool can't be written" do
      allow(described_class).to receive(:directory).and_return(Pathname("/dev/null/ingest-spool"))

      expect(described_class.spool_writable?).to be(false)
    end
  end

  describe ".replay" do
    let(:first) { attributes(body: "a\xFFb".b) }
    let(:second) { attributes }

    def as_kept(attributes) = { id: attributes[:id], body: attributes[:body], received_at: attributes[:received_at].utc.iso8601(6) }

    before do
      described_class.store(first)
      travel_to(1.second.from_now) { described_class.store(second) }
    end

    it "hands over spooled webhooks as received, oldest first, then deletes them" do
      expect([ replayed, spool.glob("*.json") ]).to eq([ [ as_kept(first), as_kept(second) ], [] ])
    end

    # The replay with Postgres failing on the second webhook.
    def replay_failing
      described_class.replay { raise ActiveRecord::ConnectionNotEstablished if it[:id] == second[:id] }
    rescue ActiveRecord::ConnectionNotEstablished
      :raised
    end

    it "keeps a webhook whose store fails, and raises" do
      expect([ replay_failing, spool.glob("*.json").size ]).to eq([ :raised, 1 ])
    end
  end
end
