require "rails_helper"

RSpec.describe ReplayJob do
  let(:event) { create(:event) }
  let(:destination) { create(:destination, endpoint: event.endpoint, url: "https://hook:pa55@api.example.com/in?token=t0k", headers: { "X-Api-Key" => "k3y" }) }
  let(:edit) do
    { "method" => "PUT", "path" => "hooks", "query" => "mode=test", "body" => Base64.strict_encode64("{}"),
      "headers" => { "Content-Type" => "application/json", "X-Shop" => "acme" } }
  end
  let(:delivery) do
    Delivery.create!(received_at: event.received_at, event_id: event.id, destination:, endpoint_id: event.endpoint_id,
                     organization_id: event.organization_id, state: "pending", request: edit)
  end
  let(:recorded) do # jsonb orders the stored edit's header names, and they're sent in that order
    { "url" => "https://hook:•••@api.example.com/in/hooks?token=•••&mode=•••", "destination_headers" => [ "X-Api-Key" ],
      "headers" => [ "X-Shop", "Content-Type", "X-Api-Key", "Idempotency-Key", "X-WebhookHQ-Event-Id", "X-WebhookHQ-Delivery-Id", "X-WebhookHQ-Attempt" ] }
  end

  it "records the URL and header names it sent with the edit, with the URL's secrets masked" do
    stub_request(:put, "https://api.example.com/in/hooks?token=t0k&mode=test").to_return(status: 200)
    described_class.perform_now(delivery.id, delivery.received_at)

    expect([ delivery.reload.request, delivery.state, delivery.request.to_json ]).to match([ edit.merge("sent" => recorded), "succeeded", not_match(/pa55|t0k|k3y/) ])
  end
end
