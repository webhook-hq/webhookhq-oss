require "rails_helper"

RSpec.describe Tunnel do
  let(:organization) { create(:organization) }
  let(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:)) }
  let(:token) { create(:access_token, organization:) }

  def open_tunnel(**attributes) = organization.tunnels.create!(endpoint:, access_token: token, name: "priya-mbp", target: "http://localhost:3000", **attributes)

  it "allows as many open tunnels as are needed" do
    3.times { open_tunnel }

    expect(organization.tunnels.build(endpoint:, access_token: token, name: "x", target: "http://localhost:4000")).to be_valid
  end

  it "closes tunnels that stopped sending heartbeats" do
    tunnel = open_tunnel(last_seen_at: 5.minutes.ago)
    described_class.close_stale!

    expect([ tunnel.reload.open?, described_class.open.count ]).to eq([ false, 0 ])
  end

  describe "delivering webhooks" do
    let!(:tunnel) { open_tunnel }

    before { create(:event, endpoint:, processed_at: nil) }

    it "sends each new webhook to open tunnels" do
      expect { EventProcessor.process_batch }.to have_broadcasted_to(tunnel.stream).with(hash_including(type: "event"))
    end

    it "records what the local app answered" do
      EventProcessor.process_batch
      TunnelDelivery.record_result(tunnel, { "delivery_id" => Delivery.sole.id, "status" => 200, "duration_ms" => 12, "body" => "ok" })

      expect([ Delivery.sole.state, Delivery.sole.attempts.sole.values_at("status", "body") ]).to eq([ "succeeded", [ 200, "ok" ] ])
    end

    it "fails what was in flight when the tunnel closes" do
      EventProcessor.process_batch
      tunnel.disconnect!

      expect(Delivery.sole.state).to eq("failed")
    end
  end

  describe "#authorized?" do
    let(:member) { create(:membership, organization:, role: "member") }
    let(:personal) { create(:access_token, organization:, user: member.user) }

    it "lets a service token see the whole organization" do
      expect(open_tunnel).to be_authorized
    end

    it "lets a member's token see every workspace" do
      expect(open_tunnel(access_token: personal)).to be_authorized
    end

    it "stops once the member leaves the organization" do
      tunnel = open_tunnel(access_token: personal)
      member.delete

      expect(tunnel).not_to be_authorized
    end

    it "stops once the token expires" do
      tunnel = open_tunnel
      token.update_columns(expires_at: 1.minute.ago) # rubocop:disable Rails/SkipsModelValidations

      expect(tunnel).not_to be_authorized
    end
  end

  describe "sending webhooks (TunnelDelivery.enqueue)" do
    it "skips and closes a tunnel whose member left" do
      member = create(:membership, organization:, role: "member")
      tunnel = open_tunnel(access_token: create(:access_token, organization:, user: member.user))
      member.delete
      event = create(:event, endpoint:)

      expect([ TunnelDelivery.enqueue([ event ]), tunnel.reload.disconnected_at ]).to match([ [], be_present ])
    end

    it "still sends to tunnels that have access" do
      tunnel = open_tunnel
      event = create(:event, endpoint:)

      expect(TunnelDelivery.enqueue([ event ]).map(&:tunnel)).to eq([ tunnel ])
    end
  end
end
