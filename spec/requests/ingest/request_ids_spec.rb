require "rails_helper"

# Every ingest answer carries our request id (X-WebhookHQ-Request-Id, RequestIds), the event
# keeps it, and each webhook gets one key=value log line with ids only (CLAUDE.md, Logging).
RSpec.describe "Ingest request ids and log lines" do
  let(:organization) { create(:organization, slug: "acme") }
  let!(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:), slug: "hooks") }
  let(:request_id) { response.headers["X-WebhookHQ-Request-Id"] }

  around do |example|
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    Rails.cache = original
  end

  before { host! ingest_host }

  def deliver(path = "/acme/hooks?api_key=qu3ry", method: :post, headers: {})
    body = { type: "invoice.paid", customer_email: "jane@example.com", card: "4242424242424242" }.to_json
    process method, path, params: (body unless method == :get),
                          headers: { "Content-Type" => "application/json", "Stripe-Signature" => "t=1,v1=s1gnature", "Authorization" => "Bearer sk_live_t0ken", **headers }
  end

  def ingest_lines(lines) = lines.grep(/Webhook (accepted|refused|spooled)/)

  describe "the X-WebhookHQ-Request-Id header" do
    it "is on an accepted webhook, and is the request id" do
      deliver

      expect([ request_id, response.headers["X-Request-Id"] ]).to eq([ request.request_id, request.request_id ])
    end

    it "is on a custom response, which can't replace it" do
      endpoint.update!(response_status: 202, response_header_pairs: [ { name: "X-Request-Id", value: "theirs" } ])
      endpoint.update_column(:response_headers, endpoint.response_headers.merge("X-WebhookHQ-Request-Id" => "forged")) # rubocop:disable Rails/SkipsModelValidations
      Rails.cache.clear
      deliver

      expect([ response.status, request_id, response.headers["X-Request-Id"] ]).to eq([ 202, request.request_id, "theirs" ])
    end

    it "is on a verification handshake" do
      deliver("/acme/hooks?challenge=dropbox-123", method: :get)

      expect([ response.body, request_id ]).to eq([ "dropbox-123", request.request_id ])
    end

    it "is on refusals" do
      deliver("/acme/nope")

      expect([ response.status, request_id ]).to eq([ 404, request.request_id ])
    end

    it "can't be set by a custom response" do
      endpoint.response_header_pairs = [ { name: "X-WebhookHQ-Request-Id", value: "mine" } ]

      expect(endpoint).not_to be_valid
    end
  end

  it "stores the request id on the event" do
    deliver

    expect(Event.sole.request_id).to eq(request_id)
  end

  describe "the log line" do
    let(:accepted_line) do
      start = "[#{request_id}] Webhook accepted organization=acme endpoint=#{endpoint.slug} method=POST bytes="
      rest = "content_type=application/json organization_id=#{organization.id} workspace_id=#{endpoint.workspace_id} " \
             "endpoint_id=#{endpoint.id} event_id=#{Event.sole.id} status=200 outcome=ok duration_ms="
      /\A#{Regexp.escape(start)}\d+ #{Regexp.escape(rest)}\d+(\.\d)?\z/
    end

    it "says it was accepted, with what troubleshooting needs: slugs, method, size, type, ids, status, duration" do
      lines = capture_log { deliver }

      expect(ingest_lines(lines).sole).to match(accepted_line)
    end

    it "caps an unknown URL's slugs and keeps only a media type, so a caller can't flood or forge the line" do
      long = "x" * 300
      lines = capture_log { deliver("/#{long}/#{long}", headers: { "Content-Type" => "text/plain; boundary=\"a b\" injected=1" }) }

      expect(ingest_lines(lines).sole).to include("organization=#{"x" * 100} endpoint=#{"x" * 100} ", "content_type=text/plain ")
        .and(exclude("injected"))
    end

    it "is the only line a webhook writes, without Rails' request lines that quote its path" do
      lines = capture_log { deliver }

      expect(lines).to eq(ingest_lines(lines)).and(have_attributes(size: 1))
    end

    it "carries the caller's own X-Request-Id, cleaned, and Cloudflare's CF-Ray" do
      lines = capture_log { deliver(headers: { "X-Request-Id" => "evt 42\n", "CF-Ray" => "8c1e2f3a4b5c6d7e-FRA" }) }

      expect(lines.sole).to match(/\A\[#{request_id}\] \[cf_ray=8c1e2f3a4b5c6d7e-FRA\] Webhook accepted .* outcome=ok client_request_id=evt42 duration_ms=\S+\z/)
    end

    it "says why an unknown endpoint was refused" do
      lines = capture_log { deliver("/acme/nope") }

      expect(ingest_lines(lines).sole).to match(/\A\[#{request_id}\] Webhook refused reason=unknown_endpoint organization=acme endpoint=nope method=POST .*status=404 duration_ms=/)
    end

    it "says why a body over 2 MB was refused" do
      lines = capture_log { deliver(headers: { "Content-Length" => 3.megabytes.to_s }) }

      expect(ingest_lines(lines).sole).to include("Webhook refused reason=too_large organization=acme", "organization_id=#{organization.id}", "endpoint_id=#{endpoint.id} status=413")
    end

    it "says why a webhook without the endpoint's secret was refused" do
      endpoint.update!(auth_header_name: "X-Api-Key", auth_secret: "k3y")
      lines = capture_log { deliver }

      expect(ingest_lines(lines).sole).to include("Webhook refused reason=endpoint_auth", "endpoint_id=#{endpoint.id} status=401")
    end

    it "says why an instant bin's webhook was refused" do
      bin, _token = Bin.create!
      travel_to bin.expires_at + 1.second
      lines = capture_log { deliver("/b/#{bin.slug}") }

      expect(ingest_lines(lines).sole).to include("Webhook refused reason=bin_expired", "status=410")
    end

    describe "when Postgres fails" do
      let(:spool) { Pathname(Dir.mktmpdir) }

      before do
        allow(IngestFallback).to receive(:directory).and_return(spool)
        allow(Ingest::Receiver).to receive(:store).and_raise(ActiveRecord::ConnectionNotEstablished)
      end

      after { FileUtils.rm_rf(spool) }

      it "warns that the webhook was spooled, with the error's class" do
        lines = capture_log { deliver }

        expect(ingest_lines(lines).sole).to match(/\A\[#{request_id}\] Webhook spooled, the database failed .*status=200 error=ActiveRecord::ConnectionNotEstablished fallback=spool duration_ms=\S+\z/)
      end

      it "logs an error saying the webhook was lost, and why, when the spool fails too" do
        allow(File).to receive(:binwrite).and_raise(Errno::ENOSPC)
        lines = capture_log(levels: true) { deliver }

        expect(lines.grep(/Webhook/).sole).to match(
          /\AERROR \[#{request_id}\] Webhook lost, the database and the spool failed .*status=200 error=ActiveRecord::ConnectionNotEstablished fallback=lost spool_error=Errno::ENOSPC duration_ms=/
        )
      end

      it "keeps the request id in the spool, so the event has it once replayed" do
        deliver
        allow(Ingest::Receiver).to receive(:store).and_call_original
        IngestSpoolReplayJob.perform_now

        expect(Event.sole.request_id).to eq(request_id)
      end
    end

    it "never logs the body, headers, query, signature or secrets" do
      endpoint.update!(auth_header_name: "X-Api-Key", auth_secret: "k3y")
      lines = capture_log { deliver(headers: { "X-Api-Key" => "k3y" }) }

      expect(lines.join("\n")).not_to match(/jane@example|4242424242|s1gnature|sk_live|t0ken|qu3ry|k3y|invoice\.paid/)
    end
  end
end
