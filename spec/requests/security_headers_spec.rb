require "rails_helper"

RSpec.describe "Security headers" do
  subject(:policy) { response.headers["Content-Security-Policy"] }

  before { get rails_health_check_path }

  it "stops other sites from framing the app" do
    expect(policy).to include("frame-ancestors 'none'")
  end

  it "only runs our own scripts, with a per-request nonce" do
    expect(policy).to match(/script-src 'self' [^;]*'nonce-[^']+'/)
  end
end
