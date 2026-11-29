require "rails_helper"

RSpec.describe Endpoint do
  let(:organization) { create(:organization, slug: "acme") }
  let(:workspace) { create(:workspace, organization:) }

  it "gets a random 10-character slug" do
    expect(create(:endpoint, workspace:).slug).to match(/\A[a-z0-9]{10}\z/)
  end

  it "has an ingest URL" do
    endpoint = create(:endpoint, workspace:, slug: "acme-stripe")

    expect(endpoint.url).to eq("http://#{Rails.configuration.x.hosts.ingest}/acme/acme-stripe")
  end

  it "keeps slugs unique within an organization" do
    create(:endpoint, workspace:, slug: "stripe")

    expect(build(:endpoint, workspace: create(:workspace, organization:), slug: "stripe")).not_to be_valid
  end

  it "lets other organizations use the same slug" do
    create(:endpoint, workspace:, slug: "stripe")
    other = create(:workspace, organization: create(:organization))

    expect(build(:endpoint, workspace: other, slug: "stripe")).to be_valid
  end

  it "takes a chosen slug" do
    expect(create(:endpoint, workspace:, slug: "acme-stripe").slug).to eq("acme-stripe")
  end

  it "allows as many endpoints as are needed" do
    create_list(:endpoint, 10, workspace:)

    expect(build(:endpoint, workspace:)).to be_valid
  end

  describe "its URL" do
    let(:endpoint) { create(:endpoint, workspace:, slug: "stripe") }

    it "can change before any webhook arrives" do
      expect(endpoint.update(slug: "stripe-prod")).to be(true)
    end

    it "is locked once webhooks have arrived" do
      create(:event, endpoint:)

      expect(endpoint.update(slug: "stripe-prod")).to be(false)
    end

    it "still lets the name change" do
      create(:event, endpoint:)

      expect(endpoint.update(name: "Stripe (production)")).to be(true)
    end
  end

  describe "secret header" do
    let(:endpoint) { create(:endpoint, workspace:) }

    it "is open by default" do
      expect(endpoint).not_to be_protected
    end

    it "stores only a digest of the secret" do
      endpoint.update!(auth_header_name: "X-Api-Key", auth_secret: "k3y")

      expect(endpoint.reload.auth_secret_digest).to eq(Digest::SHA256.hexdigest("k3y"))
    end

    it "generates a strong secret" do
      endpoint.auth_header_name = "Authorization"

      expect(endpoint.generate_auth_secret).to match(/\Awhsk_[1-9A-HJ-NP-Za-km-z]{32}\z/)
    end

    it "needs a secret once a header is set" do
      expect(endpoint.update(auth_header_name: "X-Api-Key")).to be(false)
    end

    it "explains what senders send" do
      endpoint.auth_header_name = "Authorization"

      expect(endpoint.auth_header_example("s3cret")).to eq("Authorization: Bearer s3cret")
    end
  end

  describe ".lookup" do
    around do |example|
      original = Rails.cache
      Rails.cache = ActiveSupport::Cache::MemoryStore.new
      example.run
    ensure
      Rails.cache = original
    end

    it "finds what ingest needs by slug" do
      endpoint = create(:endpoint, workspace:)

      expect(described_class.lookup("acme", endpoint.slug)).to include(id: endpoint.id, organization_id: organization.id, workspace_id: workspace.id)
    end

    it "forgets a deleted endpoint" do
      endpoint = create(:endpoint, workspace:)
      described_class.lookup("acme", endpoint.slug)
      endpoint.destroy!

      expect(described_class.lookup("acme", endpoint.slug)).to be_nil
    end

    def queries
      count = 0
      ActiveSupport::Notifications.subscribed(->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" }, "sql.active_record") { yield }
      count
    end

    it "remembers an unknown URL for a few seconds, so a sender hammering it costs no queries" do
      organization
      counts = [ "acme", "acme", "nobody", "nobody" ].map { |slug| queries { described_class.lookup(slug, "stripe") } }

      expect(counts).to eq([ 2, 0, 2, 0 ]) # organization and endpoint; organization slug and its aliases
    end

    it "forgets an unknown URL after LookupCache::MISS_TTL" do
      described_class.lookup("acme", "stripe")
      travel(LookupCache::MISS_TTL + 1.second)

      expect(queries { described_class.lookup("acme", "stripe") }).to eq(2) # the organization's slug and its aliases
    end

    it "remembers unknown URLs only until an endpoint takes one, so a new endpoint works at once" do
      described_class.lookup("acme", "stripe")
      create(:endpoint, workspace:, slug: "stripe")

      expect(described_class.lookup("acme", "stripe")).to include(organization_id: organization.id)
    end

    it "works at once under a slug an endpoint was just renamed to" do
      endpoint = create(:endpoint, workspace:, slug: "stripe")
      described_class.lookup("acme", "stripe-live")
      endpoint.update!(slug: "stripe-live")

      expect(described_class.lookup("acme", "stripe-live")).to include(id: endpoint.id)
    end

    it "works at once for a new organization at a slug that was unknown" do
      described_class.lookup("globex", "hooks")
      create(:endpoint, workspace: create(:workspace, organization: create(:organization, slug: "globex")), slug: "hooks")

      expect(described_class.lookup("globex", "hooks")).to be_present
    end

    it "works at once for an organization renamed to a slug that was unknown" do
      described_class.lookup("initech", "hooks")
      organization.update!(slug: "initech")
      create(:endpoint, workspace:, slug: "hooks")

      expect(described_class.lookup("initech", "hooks")).to be_present
    end

    it "works under a slug the organization had before its first endpoint" do
      organization.update!(slug: "acme-inc")
      endpoint = create(:endpoint, workspace:)

      expect(described_class.lookup("acme", endpoint.slug)).to include(id: endpoint.id)
    end

    it "forgets endpoints of a deleted organization" do
      endpoint = create(:endpoint, workspace:)
      described_class.lookup("acme", endpoint.slug)
      organization.destroy!

      expect(described_class.lookup("acme", endpoint.slug)).to be_nil
    end
  end
end
