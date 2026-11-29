require "rails_helper"

RSpec.describe "Access tokens" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:owner) { create(:user) }
  let(:member) { create(:user) }
  let(:tokens_path) { "/acme/settings/tokens" }

  before do
    create(:membership, organization:, user: owner, role: "owner")
    create(:membership, organization:, user: member, role: "member")
    host! app_host
  end

  def create_token(**attributes)
    post tokens_path, params: { access_token: { name: "MacBook", expires_in_days: "90", **attributes } }
  end

  it "shows a new token once" do
    sign_in member
    create_token

    expect(response.body).to include(organization.access_tokens.sole.token_hint)
  end

  it "shows the CLI's sign-in command without the token in it" do
    sign_in member
    create_token

    expect(Nokogiri::HTML(response.body).css("pre code").map(&:text)).to eq([ "whq login" ])
  end

  it "points the empty token list at whq login" do
    sign_in member
    get tokens_path

    expect(Nokogiri::HTML(response.body).css(".wh-empty code").map(&:text)).to eq([ "whq login" ])
  end

  it "keeps the page with the token out of the browser cache" do
    sign_in member
    create_token

    expect(response.headers["Cache-Control"]).to eq("no-store")
  end

  it "creates a personal token for the member" do
    sign_in member
    create_token

    expect(organization.access_tokens.sole).to have_attributes(user: member, expires_at: be_within(1.minute).of(90.days.from_now))
  end

  it "lets owners create service tokens" do
    sign_in owner
    create_token(kind: "service", expires_in_days: "")

    expect(organization.access_tokens.sole).to have_attributes(service?: true, expires_at: nil)
  end

  it "doesn't let members create service tokens" do
    sign_in member
    create_token(kind: "service")

    expect(organization.access_tokens).to be_empty
  end

  it "doesn't show members other people's tokens" do
    create(:access_token, organization:, user: owner, name: "Owner laptop")
    sign_in member
    get tokens_path

    expect(response.body).not_to include("Owner laptop")
  end

  it "lets owners revoke any token" do
    token = create(:access_token, organization:, user: member)
    sign_in owner
    delete "#{tokens_path}/#{token.id}"

    expect(AccessToken.exists?(token.id)).to be(false)
  end

  it "doesn't let members revoke other people's tokens" do
    token = create(:access_token, organization:, user: owner)
    sign_in member
    delete "#{tokens_path}/#{token.id}"

    expect(AccessToken.exists?(token.id)).to be(true)
  end
end
