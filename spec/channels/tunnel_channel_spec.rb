require "rails_helper"

RSpec.describe TunnelChannel do
  let(:organization) { create(:organization) }
  let(:token) { create(:access_token, organization:) }
  let(:tunnel) do
    organization.tunnels.create!(endpoint: create(:endpoint, workspace: create(:workspace, organization:)), access_token: token,
                                 name: "ci", target: "http://localhost:3000")
  end

  it "streams the tunnel's webhooks to the token that opened it" do
    stub_connection(access_token: token, current_user: nil)
    subscribe(tunnel_id: tunnel.id)

    expect(subscription).to have_stream_from(tunnel.stream)
  end

  it "refuses other tokens" do
    stub_connection(access_token: create(:access_token, organization:), current_user: nil)
    subscribe(tunnel_id: tunnel.id)

    expect(subscription).to be_rejected
  end

  it "closes the tunnel when the CLI goes away" do
    stub_connection(access_token: token, current_user: nil)
    subscribe(tunnel_id: tunnel.id)
    unsubscribe

    expect(tunnel.reload.disconnected_at).to be_present
  end

  # A member's tunnel, subscribed with their personal token. Returns their membership.
  def subscribe_as_member
    membership = create(:membership, organization:, role: "member")
    tunnel.update!(access_token: create(:access_token, organization:, user: membership.user))
    stub_connection(access_token: tunnel.access_token, current_user: nil)
    subscribe(tunnel_id: tunnel.id)
    membership
  end

  it "closes the tunnel at the next heartbeat once the token's member leaves" do
    subscribe_as_member.delete
    perform :heartbeat

    expect([ tunnel.reload.disconnected_at, transmissions.last ]).to match([ be_present, include("type" => "closed", "reason" => start_with("You no longer have access")) ])
  end

  it "refuses to open a tunnel whose token has expired" do
    token.update_columns(expires_at: 1.minute.ago) # rubocop:disable Rails/SkipsModelValidations
    stub_connection(access_token: token, current_user: nil)
    subscribe(tunnel_id: tunnel.id)

    expect(subscription).to be_rejected
  end
end
