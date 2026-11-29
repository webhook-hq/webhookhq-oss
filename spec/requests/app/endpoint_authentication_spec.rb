require "rails_helper"

RSpec.describe "Endpoint authentication" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:workspace) { create(:workspace, organization:, slug: "production") }
  let!(:endpoint) { create(:endpoint, workspace:, name: "Stripe") }
  let(:user) { create(:user) }
  let(:auth_path) { "/acme/production/endpoints/#{endpoint.slug}/authentication" }

  before do
    host! app_host
    sign_in user
  end

  context "with the owner" do
    before { create(:membership, organization:, user:, role: "owner") }

    it "generates a secret and shows it once" do
      patch auth_path, params: { endpoint: { auth_header_name: "Authorization", auth_secret: "" } }

      expect(response.body).to include("Authorization: Bearer whsk_")
    end

    it "keeps the page with the secret out of the browser cache" do
      patch auth_path, params: { endpoint: { auth_header_name: "X-Api-Key", auth_secret: "k3y" } }

      expect(response.headers["Cache-Control"]).to eq("no-store")
    end

    it "makes the endpoint open again" do
      endpoint.update!(auth_header_name: "X-Api-Key", auth_secret: "k3y")
      delete auth_path

      expect(endpoint.reload).not_to be_protected
    end
  end
end
