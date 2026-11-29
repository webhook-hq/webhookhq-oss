require "rails_helper"

# Organization settings use the same two-column sections as account settings (.wh-settings).
RSpec.describe "Organization settings layout" do
  let(:owner) { create(:user) }
  let(:organization) { create(:organization, slug: "acme", name: "Acme") }

  before do
    create(:workspace, organization:, slug: "production", name: "Production")
    create(:membership, organization:, user: owner, role: "owner")
    host! app_host
    sign_in owner
  end

  def section_titles(path)
    get path
    expect(response).to have_http_status(:ok)
    Capybara.string(response.body).all(".wh-settings > .wh-settings__section > .wh-settings__intro h2").map(&:text)
  end

  it "puts the organization's settings in sections" do
    expect(section_titles("/acme/settings"))
      .to eq [ "General", "Delete organization" ]
  end

  it "puts members in sections" do
    expect(section_titles("/acme/settings/members")).to eq [ "Invite someone", "Members" ]
  end

  it "puts access tokens in sections" do
    expect(section_titles("/acme/settings/tokens")).to eq [ "New token", "Tokens" ]
  end

  it "puts a workspace's settings in sections" do
    expect(section_titles("/acme/settings/workspaces/production/edit")).to eq [ "General" ]
  end
end
