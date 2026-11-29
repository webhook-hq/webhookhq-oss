require "rails_helper"

RSpec.describe Forwarding::Client do
  let(:request) do
    Forwarding::Request.new(method: "POST", uri: URI("https://api.example.com/hooks"), headers: { "Content-Type" => "application/json" }, body: "{}")
  end

  it "sends the request and records the response" do
    stub_request(:post, "https://api.example.com/hooks").with(body: "{}", headers: { "Content-Type" => "application/json" })
                                                        .to_return(status: 202, body: "queued", headers: { "X-Id" => "7" })
    result = described_class.deliver(request)

    expect([ result.success?, result.status, result.body, result.headers["x-id"] ]).to eq([ true, 202, "queued", "7" ])
  end

  it "keeps only the start of long responses" do
    stub_request(:post, "https://api.example.com/hooks").to_return(status: 500, body: "x" * 100.kilobytes)

    expect(described_class.deliver(request).body.bytesize).to eq(described_class::BODY_LIMIT)
  end

  it "reports timeouts and refused connections as results" do
    stub_request(:post, "https://api.example.com/hooks").to_timeout.then.to_raise(Errno::ECONNREFUSED)

    expect(2.times.map { described_class.deliver(request).error }).to match([ /Timed out/, /ECONNREFUSED|Connection refused/ ])
  end

  it "never connects to a private address" do
    allow(Resolv).to receive(:getaddresses).and_return([ "10.0.0.5" ])

    expect(described_class.deliver(request).error).to match(/Blocked: .*private address/)
  end

  it "reads Retry-After" do
    stub_request(:post, "https://api.example.com/hooks").to_return(status: 429, headers: { "Retry-After" => "120" })

    expect(described_class.deliver(request).retry_after).to eq(120)
  end
end
