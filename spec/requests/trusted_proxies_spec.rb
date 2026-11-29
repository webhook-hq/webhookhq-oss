require "rails_helper"

# Visitors' addresses behind a reverse proxy (config/initializers/trusted_proxies.rb).
RSpec.describe "Client IP behind a reverse proxy" do
  before do
    create(:endpoint, workspace: create(:workspace, organization: create(:organization, slug: "acme")), slug: "hooks")
    host! ingest_host
  end

  # Sends a webhook as it arrives behind a proxy on the Docker network, which adds the address it
  # was connected from to X-Forwarded-For.
  def deliver(forwarded_for)
    post "/acme/hooks", params: "{}", headers: { "Content-Type" => "application/json", "X-Forwarded-For" => forwarded_for },
                        env: { "REMOTE_ADDR" => "172.18.0.2" }
  end

  it "takes the visitor's address from the proxy's X-Forwarded-For" do
    deliver("203.0.113.9")

    expect(Event.sole.source_ip.to_s).to eq("203.0.113.9")
  end

  it "ignores an address a visitor claims, before the proxy's" do
    deliver("198.51.100.1, 203.0.113.9")

    expect(Event.sole.source_ip.to_s).to eq("203.0.113.9")
  end
end
