require "rails_helper"

RSpec.describe Forwarding::Address do
  it "allows public addresses" do
    expect(%w[93.184.215.14 2606:2800:21f:cb07:6820:80da:af6b:8b2c].map { |ip| described_class.public?(ip) }).to all(be(true))
  end

  it "blocks private, local and metadata addresses, including IPv4 inside IPv6" do
    blocked = %w[127.0.0.1 10.1.2.3 172.16.0.1 192.168.1.1 169.254.169.254 100.64.0.1 0.0.0.0 ::1 fd00::1 fe80::1 ::ffff:10.0.0.1]

    expect(blocked.map { |ip| described_class.public?(ip) }).to all(be(false))
  end

  it "refuses hosts that resolve to a private address" do
    allow(Resolv).to receive(:getaddresses).with("sneaky.example.com").and_return([ "93.184.215.14", "169.254.169.254" ])

    expect { described_class.resolve!("sneaky.example.com") }.to raise_error(described_class::Blocked, /private address/)
  end

  it "explains local hosts in forms" do
    expect(%w[localhost 127.0.0.1 [::1] db.internal api.example.com].map { |host| described_class.problem_with(host) })
      .to eq([ "is a local address", "is a private address", "is a private address", "is a local address", nil ])
  end
end
