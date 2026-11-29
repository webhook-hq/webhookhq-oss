require "rails_helper"

RSpec.describe "Sending an event to my tunnel" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:, slug: "production")) }
  let!(:event) { create(:event, endpoint:) }
  let(:user) { create(:user) }
  let(:replay_path) { "/acme/production/endpoints/#{endpoint.slug}/events/#{event.id}/tunnel_replay" }

  before do
    create(:membership, organization:, user:, role: "owner")
    host! app_host
    sign_in user
  end

  it "sends it to the user's open tunnel" do
    tunnel = organization.tunnels.create!(endpoint:, user:, access_token: create(:access_token, organization:, user:),
                                          name: "priya-mbp", target: "http://localhost:3000")

    expect { post replay_path }.to have_broadcasted_to(tunnel.stream).with(hash_including(type: "event"))
  end

  it "explains when no tunnel is listening" do
    post replay_path

    expect(flash[:alert]).to include("Run whq listen first")
  end
end
