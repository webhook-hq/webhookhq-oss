require "rails_helper"

RSpec.describe "What ingest answers" do
  let(:organization) { create(:organization, slug: "acme") }
  let!(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:), slug: "hooks") }

  around do |example|
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    Rails.cache = original
  end

  before { host! ingest_host }

  def deliver(method = :post, path = "/acme/hooks", body: "{}", headers: {})
    public_send(method, path, params: body, headers: { "Content-Type" => "application/json", **headers })
  end

  it "answers 200 with an empty body by default" do
    deliver

    expect([ response.status, response.body ]).to eq([ 200, "" ])
  end

  describe "a custom response" do
    before do
      endpoint.update!(response_status: 202, response_body: "<Response><Message>Hi</Message></Response>",
                       response_header_pairs: [ { name: "Content-Type", value: "text/xml" }, { name: "X-Bot", value: "1" } ])
    end

    it "sends the status, headers and body, after storing the webhook" do
      deliver

      expect([ response.status, response.media_type, response.headers["X-Bot"], response.body, Event.count ])
        .to eq([ 202, "text/xml", "1", "<Response><Message>Hi</Message></Response>", 1 ])
    end

    it "is sandboxed, so it can't host pages on our domain" do
      deliver

      expect(response.headers.slice("X-Content-Type-Options", "Content-Security-Policy").values).to eq([ "nosniff", "sandbox; default-src 'none'" ])
    end
  end

  it "waits the delay" do
    endpoint.update!(response_delay_ms: 1500)
    allow(EndpointResponse).to receive(:sleep)
    deliver

    expect(EndpointResponse).to have_received(:sleep).with(1.5)
  end

  describe "a delay" do
    let(:slept) { [] }

    before do
      endpoint.update!(response_status: 202, response_delay_ms: 1500)
      allow(EndpointResponse).to receive(:sleep) { |seconds| slept << seconds }
    end

    after { EndpointResponse::PROCESS_DELAYS.value = 0 }

    def accepted_line = capture_log { deliver }.grep(/Webhook accepted/).sole[/ delay=\w+/]

    it "says on the webhook's line whether it waited or, with the process's delays taken, skipped it" do
      waited = accepted_line
      EndpointResponse::PROCESS_DELAYS.value = EndpointResponse::MAX_PROCESS_DELAYS

      expect([ waited, accepted_line, response.status, Event.count, slept ]).to eq([ " delay=waited", " delay=skipped", 202, 2, [ 1.5 ] ])
    end
  end

  describe "verification handshakes" do
    it "echoes Slack's url_verification challenge" do
      deliver(body: { type: "url_verification", token: "x", challenge: "3eZbrw1aBm2rZgRNFdxV2595E9CY3gmdALWMmHkvFXO7tYXAYM8P" }.to_json)

      expect([ response.body, response.media_type, Event.count ]).to eq([ "3eZbrw1aBm2rZgRNFdxV2595E9CY3gmdALWMmHkvFXO7tYXAYM8P", "text/plain", 1 ])
    end

    it "echoes Microsoft Graph's validationToken" do
      deliver(:post, "/acme/hooks?validationToken=Validation%3A+Testing+client")

      expect(response.body).to eq("Validation: Testing client")
    end

    it "echoes Meta's hub.challenge" do
      deliver(:get, "/acme/hooks?hub.mode=subscribe&hub.challenge=1158201444&hub.verify_token=abc", body: nil)

      expect(response.body).to eq("1158201444")
    end

    it "answers Okta's verification header" do
      deliver(:get, body: nil, headers: { "X-Okta-Verification-Challenge" => "fYt5pSVo" })

      expect(response.parsed_body).to eq("verification" => "fYt5pSVo")
    end

    it "takes precedence over a custom response" do
      endpoint.update!(response_status: 500)
      deliver(:get, "/acme/hooks?challenge=dropbox-123", body: nil)

      expect([ response.status, response.body ]).to eq([ 200, "dropbox-123" ])
    end
  end
end
