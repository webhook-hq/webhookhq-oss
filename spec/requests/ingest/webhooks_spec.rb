require "rails_helper"

RSpec.describe "Ingest" do
  let(:endpoint) { create(:endpoint, workspace: create(:workspace, organization: create(:organization, slug: "acme")), slug: "stripe") }

  before { host! ingest_host }

  def deliver(path = "/acme/stripe", method: :post, body: { type: "invoice.paid", amount: 4900 }.to_json, headers: {})
    process method, path, params: body, headers: { "Content-Type" => "application/json", "Stripe-Signature" => "t=1,v1=abc" }.merge(headers)
  end

  it "answers 404 for an unknown endpoint" do
    deliver("/acme/nope")

    expect(response).to have_http_status(:not_found)
  end

  it "stores where the webhook went" do
    endpoint
    deliver("/acme/stripe/orders?shop=acme")

    expect(Event.sole).to have_attributes(endpoint_id: endpoint.id, organization_id: endpoint.organization_id, http_method: "POST",
                                          path: "orders", query_string: "shop=acme")
  end

  it "stores the body and headers exactly as received" do
    endpoint
    deliver

    expect(Event.sole).to have_attributes(body: '{"type":"invoice.paid","amount":4900}', content_type: "application/json",
                                          headers: include("Stripe-Signature" => "t=1,v1=abc", "Content-Type" => "application/json"))
  end

  it "stores header bytes that aren't UTF-8 as U+FFFD, and UTF-8 sent as bytes as it is" do
    endpoint
    deliver(headers: { "X-Latin1" => "caf\xE9".b, "X-Utf8" => "café".b })

    expect([ response.status, Event.sole.headers.values_at("X-Latin1", "X-Utf8") ]).to eq([ 200, [ "caf\u{FFFD}", "café" ] ])
  end

  it "keeps the body's bytes unchanged" do
    endpoint
    deliver(body: "caf\xE9".b, headers: { "Content-Type" => "text/plain" })

    expect(Event.sole.body).to eq("caf\xE9".b)
  end

  it "accepts any method" do
    endpoint
    deliver(method: :put)

    expect([ response.status, Event.sole.http_method ]).to eq([ 200, "PUT" ])
  end

  it "rejects bodies over 2 MB" do
    endpoint
    deliver(headers: { "Content-Length" => 3.megabytes.to_s })

    expect(response).to have_http_status(:content_too_large)
  end

  it "works out the event type and sender once processed" do
    endpoint
    deliver
    EventProcessor.process_batch

    expect(Event.sole).to have_attributes(event_type: "invoice.paid", source: "Stripe")
  end

  it "doesn't parse the body into params, so it never reaches the request log" do
    endpoint
    deliver

    expect(request.request_parameters).to eq({})
  end

  describe "an endpoint with a secret header" do
    around do |example|
      original = Rails.cache
      Rails.cache = ActiveSupport::Cache::MemoryStore.new
      example.run
    ensure
      Rails.cache = original
    end

    before { endpoint.update!(auth_header_name: "X-Api-Key", auth_secret: "k3y") }

    it "refuses requests without the secret, without storing them" do
      deliver

      expect([ response.status, Event.count ]).to eq([ 401, 0 ])
    end

    it "counts refused requests" do
      2.times { deliver(headers: { "X-Api-Key" => "wrong" }) }

      expect(EndpointRejections.last_day(endpoint.id)).to eq(2)
    end

    it "accepts the secret and masks it before storing" do
      deliver(headers: { "X-Api-Key" => "k3y" })

      expect(Event.sole.headers["X-Api-Key"]).to eq("[verified]")
    end
  end

  describe "when Postgres fails" do
    let(:spool) { Pathname(Dir.mktmpdir) }

    before do
      allow(IngestFallback).to receive(:directory).and_return(spool)
      allow(Ingest::Receiver).to receive(:store).and_raise(ActiveRecord::ConnectionNotEstablished)
    end

    after { FileUtils.rm_rf(spool) }

    it "still answers 200 and spools the webhook" do
      endpoint
      deliver

      expect([ response.status, spool.glob("*.json").size ]).to eq([ 200, 1 ])
    end

    it "replays the spool once the database is back" do
      endpoint
      deliver
      allow(Ingest::Receiver).to receive(:store).and_call_original
      IngestSpoolReplayJob.perform_now

      expect([ Event.sole.body, spool.glob("*.json") ]).to eq([ '{"type":"invoice.paid","amount":4900}', [] ])
    end

    it "still answers 200 and spools a header that isn't UTF-8" do
      endpoint
      deliver(headers: { "X-Latin1" => "caf\xE9".b })

      expect([ response.status, spool.glob("*.json").size ]).to eq([ 200, 1 ])
    end

    it "still gives the sender its usual reply when the spool can't be written either" do
      allow(File).to receive(:binwrite).and_raise(Errno::ENOSPC)
      endpoint
      deliver

      expect([ response.status, response.body ]).to eq([ 200, "" ])
    end

    context "with a spooled webhook a replay stored but couldn't delete" do
      before do
        endpoint
        deliver
        allow(Ingest::Receiver).to receive(:store).and_call_original
        allow(File).to receive(:delete).and_raise(Errno::EACCES)
        begin
          IngestSpoolReplayJob.perform_now
        rescue Errno::EACCES
          nil
        end
        allow(File).to receive(:delete).and_call_original
      end

      it "deletes it on the next replay without storing it twice" do
        IngestSpoolReplayJob.perform_now

        expect([ Event.count, spool.glob("*.json") ]).to eq([ 1, [] ])
      end
    end
  end
end
