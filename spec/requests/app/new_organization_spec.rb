require "rails_helper"

RSpec.describe "Creating and joining organizations" do
  let(:user) { create(:user, email: "sam@example.com", name: "Sam Lee") }

  before do
    host! app_host
    sign_in user
  end

  it "welcomes users without an organization" do
    get "/"

    expect(response.body).to include("Welcome, Sam", "Create an organization")
  end

  it "creates an organization with a Default workspace, owned by the user" do
    post "/organizations", params: { organization: { name: "Acme" } }

    expect(user.memberships.sole).to have_attributes(role: "owner", organization: have_attributes(name: "Acme", workspaces: [ have_attributes(slug: "default") ]))
  end

  it "opens the new organization's workspace" do
    post "/organizations", params: { organization: { name: "Acme" } }

    expect(response).to redirect_to("http://#{app_host}/acme/default")
  end

  it "lets a user own several organizations" do
    post "/organizations", params: { organization: { name: "Acme" } }
    post "/organizations", params: { organization: { name: "Second" } }

    expect(user.organizations.count).to eq(2)
  end

  it "needs a name" do
    post "/organizations", params: { organization: { name: "" } }

    expect(response).to have_http_status(:unprocessable_content)
  end

  describe "invitations on the welcome page" do
    let(:organization) { create(:organization, name: "Acme", slug: "acme").tap { |o| create(:workspace, organization: o, slug: "default") } }
    let!(:invitation) { create(:invitation, organization:, email: "sam@example.com", role: "admin") }

    it "lists them" do
      get "/"

      expect(response.body).to include("been invited", "Acme")
    end

    it "joins without the email link" do
      post "/invitations/#{invitation.id}/join"

      expect(user.memberships.sole).to have_attributes(organization:, role: "admin")
    end

    it "keeps the message through the redirects to the user's workspace" do
      create(:membership, user:, organization: create(:organization, slug: "own").tap { |o| create(:workspace, organization: o) })
      invitation.update!(expires_at: 1.minute.ago)
      post "/invitations/#{invitation.id}/join"
      2.times { follow_redirect! }

      expect([ request.path, response.body.include?("That invitation has expired") ]).to eq [ "/own/#{Workspace.find_by!(organization: Organization.find_by!(slug: "own")).slug}", true ]
    end

    it "does not join an invitation for someone else" do
      other = create(:invitation, organization:, email: "eve@example.com")
      post "/invitations/#{other.id}/join"

      expect(response).to have_http_status(:not_found)
    end
  end
end
