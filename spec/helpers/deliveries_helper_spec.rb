require "rails_helper"

RSpec.describe DeliveriesHelper do
  it "masks the password and query values of a destination's URL" do
    destination = build(:destination, url: "https://hook:s3cret@example.com/in?key=abc&b=2")

    expect(helper.masked_destination_url(destination)).to eq("https://hook:•••@example.com/in?key=•••&b=•••")
  end

  it "treats credentials, signatures and secret-looking names as secret headers" do
    names = %w[Authorization Cookie Stripe-Signature X-Shopify-Hmac-Sha256 X-Api-Key X-Auth-Token Client-Secret Idempotency-Key Content-Type X-Shop]

    expect(names.select { |name| helper.secret_header?(name) }).to eq(%w[Authorization Cookie Stripe-Signature X-Shopify-Hmac-Sha256 X-Api-Key X-Auth-Token Client-Secret])
  end

  describe "#sent_request" do
    let(:event) { create(:event) }
    let(:edit) do
      { "method" => "POST", "path" => "hooks", "query" => "a=1", "body" => Base64.strict_encode64('{"a":1}'),
        "headers" => { "Content-Type" => "application/json", "Stripe-Signature" => "t=1,v1=abc", "X-Api-Key" => "typed", "X-Team" => "payments",
                       "X-Override" => "edited" } }
    end
    let(:sent) do
      { "url" => "https://api.example.com/in/hooks?a=•••",
        "headers" => [ "Content-Type", "Stripe-Signature", "X-Api-Key", "X-Team", "X-Override", "X-Destination", "Idempotency-Key", "X-WebhookHQ-Event-Id",
                       "X-WebhookHQ-Delivery-Id", "X-WebhookHQ-Attempt" ],
        "destination_headers" => %w[X-Override X-Destination] }
    end

    let(:delivery) { Delivery.new(id: SecureRandom.uuid, received_at: event.received_at, event_id: event.id, request: edit.merge("sent" => sent)) }
    let(:shown_headers) do
      [ [ "Content-Type", "application/json" ], [ "Stripe-Signature", "•••" ], [ "X-Api-Key", "•••" ], [ "X-Team", "payments" ], [ "X-Override", "•••" ],
        [ "X-Destination", "•••" ], [ "Idempotency-Key", delivery.id ], [ "X-WebhookHQ-Event-Id", event.id ], [ "X-WebhookHQ-Delivery-Id", delivery.id ],
        [ "X-WebhookHQ-Attempt", "1" ] ]
    end

    def delivery_for(request) = Delivery.new(id: SecureRandom.uuid, received_at: event.received_at, event_id: event.id, request:)

    it "shows the recorded URL and headers, with the destination's and secret headers masked" do
      request = helper.sent_request(delivery)

      expect([ request.method, request.url, request.headers ]).to eq([ "POST", "https://api.example.com/in/hooks?a=•••", shown_headers ])
    end

    it "pretty-prints a JSON body" do
      request = helper.sent_request(delivery)

      expect([ request.body, request.pretty_body, request.json? ]).to eq([ '{"a":1}', "{\n  \"a\": 1\n}", true ])
    end

    it "shows the stored edit's path and headers when nothing was recorded (tunnels, older replays), and leaves binary bodies out" do
      request = helper.sent_request(delivery_for(edit.merge("body" => Base64.strict_encode64("\xFF\x00\xFE".b))))

      expect([ request.url, request.headers.to_h.values_at("X-Team", "X-Api-Key"), request.body, request.binary_size ]).to eq([ "/hooks?a=1", %w[payments •••], nil, 3 ])
    end
  end
end
