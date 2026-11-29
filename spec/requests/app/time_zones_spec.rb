require "rails_helper"

RSpec.describe "Time zones" do
  let(:organization) { create(:organization, slug: "acme", time_zone: "Asia/Kolkata") }
  let(:workspace) { create(:workspace, organization:, slug: "default") }
  let(:endpoint) { create(:endpoint, workspace:, slug: "stripe") }
  let(:user) { create(:user) }
  let(:received_at) { Time.utc(2026, 10, 27, 1, 0, 0) }

  before do
    create(:membership, organization:, user:, role: "owner")
    host! app_host
    sign_in user
  end

  def event_page
    event = create(:event, endpoint:, received_at:)
    get "/acme/default/endpoints/stripe/events/#{event.id}"
    response.body
  end

  it "shows times in the organization's time zone" do
    expect(event_page).to include("Oct 27, 2026 06:30:00 IST")
  end

  it "uses the user's own time zone when they've set one" do
    user.update!(time_zone: "America/New_York")

    expect(event_page).to include("Oct 26, 2026 21:00:00 EDT")
  end

  it "saves the user's preference without a password" do
    patch "/account/preferences", params: { user: { time_zone: "Europe/Berlin" } }

    expect(user.reload.time_zone).to eq("Europe/Berlin")
  end

  it "lets the user go back to the organization's time zone" do
    user.update!(time_zone: "Europe/Berlin")
    patch "/account/preferences", params: { user: { time_zone: "" } }

    expect(user.reload.time_zone).to be_nil
  end

  it "lets owners set the organization's time zone" do
    patch "/acme/settings", params: { organization: { name: "Acme", slug: "acme", time_zone: "Europe/London" } }

    expect(organization.reload.time_zone).to eq("Europe/London")
  end

  it "rejects unknown time zones" do
    patch "/account/preferences", params: { user: { time_zone: "Mars/Olympus" } }

    expect(user.reload.time_zone).to be_nil
  end
end
