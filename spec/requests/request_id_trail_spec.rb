require "rails_helper"

# One search on a request id follows the work it started (CLAUDE.md, Logging): a webhook's
# ingest line, its event and every delivery attempt share the ingest request's id, and jobs a
# request enqueues carry its id and log under it.
RSpec.describe "Request id trail" do
  let(:organization) { create(:organization, slug: "acme") }
  let!(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:, slug: "production"), slug: "stripe") }
  let!(:destination) { create(:destination, endpoint:, url: "https://api.example.com/in", headers: { "X-Api-Key" => "d3st-k3y" }) }

  def body = { type: "invoice.paid", customer_email: "jane@example.com" }.to_json

  # What bin/deliveries does (Forwarding::Dispatcher), without its threads.
  def send_due
    jobs = WhqLog.work { Forwarding::Claim.call(50) }
    WhqLog.work { Forwarding::Recorder.record(jobs.map { |job| [ job, Forwarding::Client.deliver(job.request) ] }) }
  end

  def make_due = DeliveryQueue.update_all(next_attempt_at: 1.second.ago) # rubocop:disable Rails/SkipsModelValidations

  describe "a webhook" do
    let(:request_id) { response.headers["X-WebhookHQ-Request-Id"] }

    before do
      stub_request(:post, "https://api.example.com/in/hooks").to_return({ status: 503, body: "jane@example.com is down" }, { status: 200 })
      host! ingest_host
    end

    def deliver_and_forward
      capture_log do
        post "/acme/stripe/hooks", params: body, headers: { "Content-Type" => "application/json", "Stripe-Signature" => "t=1,v1=s1gnature" }
        WhqLog.work { EventProcessor.process_batch }
        send_due
        make_due
        send_due
      end
    end

    it "shares the ingest request's id with its event and every delivery attempt" do
      deliver_and_forward
      delivery = Delivery.sole

      expect([ Event.sole.request_id, *delivery.attempts.pluck("request_id") ]).to eq([ request_id ] * 3)
    end

    it "logs the ingest line and each attempt with that id" do
      lines = deliver_and_forward.grep(/#{request_id}/)

      expect(lines.filter_map { |line| line[/Webhook accepted|Delivery failed, retrying|Delivery succeeded/] })
        .to eq([ "Webhook accepted", "Delivery failed, retrying", "Delivery succeeded" ])
    end

    def ids = "request_id=#{request_id} organization_id=#{organization.id} endpoint_id=#{endpoint.id} event_id=#{Event.sole.id} " \
              "destination_id=#{destination.id} delivery_id=#{Delivery.sole.id}"

    it "logs each attempt with the documented keys" do
      lines = deliver_and_forward

      expect(lines.grep(/Delivery (failed|succeeded)/).map { |line| line.sub(/\A\[[^\]]+\] /, "").sub(/duration_ms=\d+/, "duration_ms=N") })
        .to match([ /\ADelivery failed, retrying #{ids} attempt=1 status=503 duration_ms=N outcome=retrying retry_at=\d{4}-\d\d-\d\dT[\d:]{8}Z\z/,
                    "Delivery succeeded #{ids} attempt=2 status=200 duration_ms=N outcome=ok" ])
    end

    it "never logs the body, headers, signature, destination secrets or the response" do
      lines = deliver_and_forward

      expect(lines.join("\n")).not_to match(/jane@example|invoice\.paid|s1gnature|d3st-k3y|api\.example\.com|is down/)
    end
  end

  describe "a request that enqueues a job" do
    let(:user) { create(:user) }
    let!(:event) { create(:event, endpoint:, path: "hooks", body:) }

    before do
      create(:membership, organization:, user:, role: "owner")
      host! app_host
      sign_in user
      stub_request(:post, "https://api.example.com/in/hooks").to_return(status: 200)
    end

    def send_replay
      post "/acme/production/endpoints/stripe/events/#{event.id}/replay",
           params: { edited_request: { http_method: "POST", path: "hooks", query: "", body: "{}", target: "destination", destination_id: destination.id } }
    end

    it "gives the job its id" do
      send_replay

      expect(enqueued_jobs.sole["request_id"]).to eq(response.headers["X-Request-Id"])
    end

    it "logs the job's lines, Active Job's own included, under that id, and records it on the attempt" do
      send_replay
      request_id = response.headers["X-Request-Id"]
      lines = capture_log { perform_enqueued_jobs }

      expect([ lines.grep(/Performing ReplayJob|Performed ReplayJob|Replay succeeded/).map { |line| line[/\A\[[^\]]+\]/] }, Delivery.sole.attempts.sole["request_id"] ])
        .to eq([ [ "[#{request_id}]" ] * 3, request_id ])
    end

    it "gives a job no request started an id of its own" do
      lines = capture_log { RefreshEndpointJob.perform_now(endpoint.id) }

      expect(lines.grep(/Performed RefreshEndpointJob/).sole).to match(/\A\[\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\] \[ActiveJob\]/)
    end
  end
end
