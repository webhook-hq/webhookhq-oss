require "rails_helper"

RSpec.describe "Organizations and workspaces" do
  let(:user) { build(:user).tap { |u| u.build_personal_organization && u.save! } }
  let(:organization) { user.organizations.sole }
  let(:org_path) { "/#{organization.slug}" }

  before do
    host! app_host
    sign_in user
  end

  it "shows the workspace page" do
    get "#{org_path}/default"

    expect(response.body).to include("Create your first endpoint")
  end

  it "escapes the page title once" do
    get "#{org_path}/default"

    expect(response.body).to include("<title>Default · Priya&#39;s organization · WebhookHQ</title>")
  end

  it "returns 404 for an organization the user doesn't belong to" do
    other = create(:organization, slug: "someone-else")
    create(:workspace, organization: other, slug: "default")
    get "/someone-else/default"

    expect(response).to have_http_status(:not_found)
  end

  it "lets the owner rename the organization" do
    patch "#{org_path}/settings", params: { organization: { name: "Acme", slug: "acme" } }

    expect(organization.reload).to have_attributes(name: "Acme", slug: "acme")
  end

  describe "after the organization changes its URL" do
    before { organization.update!(slug: "acme") }

    it "redirects old app URLs to the same page under the new slug" do
      paths = [ "", "/default", "/settings", "/settings/members?page=2" ]
      answers = paths.map { |path| get("/#{organization.slug_aliases.sole.slug}#{path}") && [ response.status, response.location ] }

      expect(answers).to eq(paths.map { |path| [ 301, "http://#{app_host}/acme#{path}" ] })
    end

    it "redirects pages that need what the redirect never loads" do
      endpoint = create(:endpoint, workspace: organization.workspaces.first, organization:)
      get "/#{organization.slug_aliases.sole.slug}/default/endpoints/#{endpoint.slug}/edit"

      expect(response).to redirect_to("http://#{app_host}/acme/default/endpoints/#{endpoint.slug}/edit")
    end

    it "doesn't redirect form posts to an old URL" do
      patch "/#{organization.slug_aliases.sole.slug}/settings", params: { organization: { name: "Other" } }

      expect([ response.status, organization.reload.name ]).to eq([ 404, "Priya's organization" ])
    end

    it "keeps old ingest URLs working" do
      endpoint = create(:endpoint, workspace: organization.workspaces.first, organization:)
      host! ingest_host

      expect { post "/#{organization.slug_aliases.sole.slug}/#{endpoint.slug}", params: "{}" }
        .to change(endpoint.events, :count).by(1)
    end

    it "returns 404 for the old slug to someone who isn't a member" do
      old = organization.slug_aliases.sole.slug
      stranger = build(:user, email: "stranger@example.com").tap { |u| u.build_personal_organization && u.save! }
      sign_in stranger
      get "/#{old}/settings"

      expect(response).to have_http_status(:not_found)
    end

    describe "when another organization holds the old slug" do
      let(:old) { organization.slug_aliases.sole.slug }
      # Validation keeps other organizations off an alias; this covers data from before it.
      let!(:holder) { create(:organization, name: "Holder", slug: "holder").tap { |o| o.update_columns(slug: old) } }

      before { create(:workspace, organization: holder, slug: "default") }

      it "opens that organization for its members" do
        create(:membership, organization: holder, user:, role: :admin)
        get "/#{old}/default"

        expect(response.body).to include(" · Holder · WebhookHQ</title>")
      end

      it "returns 404 to everyone else, never the renamed organization" do
        get "/#{old}/default"

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "once the organization has an endpoint" do
    before { create(:endpoint, workspace: organization.workspaces.first, organization:) }

    it "shows the URL as locked" do
      get "#{org_path}/settings"

      expect(response.body).to include("Locked: it's part of your endpoint URLs")
    end

    it "keeps the slug but saves the rest" do
      old_slug = organization.slug
      patch "#{org_path}/settings", params: { organization: { name: "Acme", slug: "acme" } }

      expect(organization.reload).to have_attributes(name: "Acme", slug: old_slug)
    end
  end

  it "doesn't let members change settings" do
    member = create(:user)
    create(:membership, organization:, user: member, role: "member")
    sign_in member
    patch "#{org_path}/settings", params: { organization: { name: "Taken over" } }

    expect(organization.reload.name).not_to eq("Taken over")
  end

  it "rejects a reserved organization slug" do
    patch "#{org_path}/settings", params: { organization: { name: "Acme", slug: "settings" } }

    expect(response).to have_http_status(:unprocessable_content)
  end

  it "creates workspaces" do
    post "#{org_path}/settings/workspaces", params: { workspace: { name: "Staging" } }

    expect(response).to redirect_to("http://#{app_host}#{org_path}/staging")
  end

  it "keeps the last workspace" do
    delete "#{org_path}/settings/workspaces/default"

    expect(organization.workspaces.count).to eq(1)
  end
end
