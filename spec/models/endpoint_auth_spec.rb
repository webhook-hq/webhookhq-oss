require "rails_helper"

RSpec.describe EndpointAuth do
  def request_with(headers) = ActionDispatch::Request.new(Rack::MockRequest.env_for("/", headers.transform_keys { |k| "HTTP_#{k.upcase.tr("-", "_")}" }))

  let(:protected_endpoint) { { auth_header_name: "Authorization", auth_secret_digest: described_class.digest("whsk_secret") } }

  it "lets anything through an open endpoint" do
    expect(described_class.allowed?({ auth_header_name: nil }, request_with({}))).to be(true)
  end

  it "accepts the secret as a Bearer token" do
    expect(described_class.allowed?(protected_endpoint, request_with("Authorization" => "Bearer whsk_secret"))).to be(true)
  end

  it "accepts the bare secret in Authorization" do
    expect(described_class.allowed?(protected_endpoint, request_with("Authorization" => "whsk_secret"))).to be(true)
  end

  it "refuses a wrong or missing secret" do
    expect([ request_with("Authorization" => "Bearer nope"), request_with({}) ].map { |r| described_class.allowed?(protected_endpoint, r) }).to eq([ false, false ])
  end

  it "checks a header of the owner's choosing" do
    endpoint = { auth_header_name: "X-Api-Key", auth_secret_digest: described_class.digest("k3y") }

    expect(described_class.allowed?(endpoint, request_with("X-Api-Key" => "k3y"))).to be(true)
  end
end
