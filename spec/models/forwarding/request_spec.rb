require "rails_helper"

RSpec.describe Forwarding::Request do
  let(:destination) { build(:destination, url: "https://api.example.com/hooks?team=7") }
  let(:event) do
    build(:event, id: SecureRandom.uuid, http_method: "POST", path: "stripe", query_string: "live=1", body: "  \n",
                  headers: { "Content-Type" => "application/json", "Stripe-Signature" => "t=1,v1=abc", "Host" => "in.webhookhq.test",
                             "X-Forwarded-For" => "1.2.3.4", "Cf-Ray" => "abc", "X-Api-Key" => "[verified]" })
  end

  def build_request(attempt: 1) = described_class.build(event:, destination:, delivery_id: "delivery-1", attempt:)

  it "appends the webhook's path and query to the destination URL" do
    expect(build_request.uri.to_s).to eq("https://api.example.com/hooks/stripe?team=7&live=1")
  end

  it "keeps the sender's headers and body, without connection headers or the endpoint secret" do
    request = build_request

    expect([ request.headers.keys.first(2), request.headers.keys & %w[Host X-Forwarded-For Cf-Ray X-Api-Key], request.body ])
      .to eq([ %w[Content-Type Stripe-Signature], [], "  \n" ])
  end

  it "adds the destination's headers, replacing the sender's of the same name" do
    destination.headers = { "content-type" => "application/vnd.acme+json", "Authorization" => "Bearer k3y" }

    expect(build_request.headers.slice("Content-Type", "content-type", "Authorization"))
      .to eq("content-type" => "application/vnd.acme+json", "Authorization" => "Bearer k3y")
  end

  it "adds ids and an idempotency key that stays the same across attempts" do
    keys = [ build_request(attempt: 1), build_request(attempt: 2) ].map { |request| request.headers["Idempotency-Key"] }

    expect([ keys.uniq, build_request(attempt: 2).headers["X-WebhookHQ-Attempt"] ]).to eq([ [ "delivery-1" ], "2" ])
  end
end
