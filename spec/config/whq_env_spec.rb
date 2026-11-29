require "rails_helper"

RSpec.describe WhqEnv do
  around do |example|
    saved = ENV.to_h.slice("WHQ_EXAMPLE", "WHQ_REDIS_URL")
    example.run
  ensure
    ENV.delete("WHQ_EXAMPLE")
    ENV.delete("WHQ_REDIS_URL")
    ENV.update(saved)
  end

  it "reads WHQ_-prefixed settings, with a default" do
    ENV["WHQ_EXAMPLE"] = "value"

    expect([ described_class.fetch("EXAMPLE"), described_class.fetch("MISSING", "default") ]).to eq(%w[value default])
  end

  it "reads secrets as JSON objects" do
    ENV["WHQ_EXAMPLE"] = '{"username": "webhookhq", "port": 5432}'

    expect(described_class.secret("EXAMPLE")).to eq("username" => "webhookhq", "port" => 5432)
  end

  it "reads lists of IP ranges, separated by commas or spaces" do
    ENV["WHQ_EXAMPLE"] = "203.0.113.0/24, 2001:db8::/32 198.51.100.7"

    expect(described_class.ip_ranges("EXAMPLE")).to eq([ IPAddr.new("203.0.113.0/24"), IPAddr.new("2001:db8::/32"), IPAddr.new("198.51.100.7") ])
  end

  it "treats a missing list of IP ranges as empty" do
    expect(described_class.ip_ranges("MISSING")).to eq([])
  end

  it "refuses an entry that isn't an IP range" do
    ENV["WHQ_EXAMPLE"] = "203.0.113.0/24, proxy.internal"

    expect { described_class.ip_ranges("EXAMPLE") }.to raise_error(ArgumentError, /WHQ_EXAMPLE must list IP addresses/)
  end

  it "treats a missing secret as empty" do
    expect(described_class.secret("MISSING")).to eq({})
  end

  it "refuses a secret that isn't JSON, without showing its value" do
    ENV["WHQ_EXAMPLE"] = "hunter2"

    expect { described_class.secret("EXAMPLE") }.to raise_error(ArgumentError, /\AWHQ_EXAMPLE isn't valid JSON[^h]*\z/)
  end

  it "reads Valkey's URL" do
    ENV["WHQ_REDIS_URL"] = "rediss://:token@valkey.example.com:6379/0"

    expect(described_class.redis_url("redis://localhost:6379/0")).to eq("rediss://:token@valkey.example.com:6379/0")
  end

  it "uses the default Valkey URL when none is set" do
    ENV.delete("WHQ_REDIS_URL")

    expect(described_class.redis_url("redis://localhost:6379/0")).to eq("redis://localhost:6379/0")
  end

  [ "$(printf 'rediss://:%s@%s:6379/0' \\", "https://token@example.com", "rediss://:token@:6379/0" ].each do |broken|
    it "refuses to boot with the broken Valkey URL #{broken.inspect}, without showing it" do
      ENV["WHQ_REDIS_URL"] = broken

      expect { described_class.redis_url("redis://localhost:6379/0") }
        .to raise_error(ArgumentError, "WHQ_REDIS_URL must be a redis:// or rediss:// URL with a host, like rediss://:<token>@<host>:6379/0")
    end
  end
end
