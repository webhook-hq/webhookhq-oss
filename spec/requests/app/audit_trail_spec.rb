require "rails_helper"

RSpec.describe "Audit trail" do
  let(:owner) { create(:user, name: "Priya Shah") }
  let(:organization) { create(:organization, slug: "acme") }
  let(:workspace) { create(:workspace, organization:, slug: "production", name: "Production") }
  let(:endpoint) { create(:endpoint, workspace:, name: "Stripe charges") }
  let(:endpoint_path) { "/acme/production/endpoints/#{endpoint.slug}" }

  before do
    create(:membership, organization:, user: owner, role: "owner")
    host! app_host
    sign_in owner
  end

  def versions = AuditVersion.where(organization_id: organization.id)

  def changes_of(version) = ActiveSupport::JSON.decode(version.object_changes)

  describe "recording" do
    it "keeps a version of each change, with who made it and from where" do
      patch endpoint_path, params: { endpoint: { name: "Stripe payments" } }

      version = versions.where(item_type: "Endpoint", event: "update").sole

      expect([ version, changes_of(version) ])
        .to match([ have_attributes(whodunnit: "user:#{owner.id}", workspace_id: workspace.id, ip_address: IPAddr.new("127.0.0.1")),
                    include("name" => [ "Stripe charges", "Stripe payments" ]) ])
    end

    it "stores versions in the audit database" do
      expect(AuditVersion.connection_db_config.name).to eq("audit")
    end

    it "never stores secrets" do
      patch "#{endpoint_path}/signature", params: { endpoint: { signature_scheme: "stripe", signing_secret: "whsec_live_secret" } }

      expect(versions.where(item_type: "Endpoint").pluck(:object, :object_changes).join).not_to include("whsec_live_secret")
    end

    it "keeps only the host of destination URLs" do
      post "#{endpoint_path}/destinations", params: { destination: { url: "https://user:pass@hooks.acme.com/in?key=abc" } }

      expect(changes_of(versions.where(item_type: "Destination").sole)["url"]).to eq([ nil, "https://hooks.acme.com/…" ])
    end

    it "records changes made with an access token as the token" do
      token = create(:access_token, organization:, name: "CI deploys")
      workspace
      post "/api/v1/endpoints", params: { workspace: "production", name: "GitHub" }, headers: { "Authorization" => "Bearer #{token.token}" }, as: :json

      expect(versions.where(item_type: "Endpoint").sole.whodunnit).to eq("token:#{token.id}")
    end

    it "ignores columns that change on their own" do
      token = create(:access_token, organization:)

      expect { token.update!(last_used_at: Time.current) }.not_to change(versions, :count)
    end

    it "doesn't version instant bins" do
      expect { Bin.create! }.not_to change(AuditVersion, :count)
    end

    it "erases an organization's history with it" do
      endpoint
      organization.destroy!

      expect(AuditVersion.where(organization_id: organization.id)).to be_empty
    end

    it "deletes versions after a year" do
      endpoint
      AuditVersion.update_all(created_at: 13.months.ago) # rubocop:disable Rails/SkipsModelValidations
      EventRetention.run

      expect(AuditVersion.count).to eq(0)
    end
  end

  describe "audit lines" do
    it "writes one for every action, in Rails' text format with ids" do
      lines = capture_audit_lines { get endpoint_path }

      expect(lines).to eq([ "[#{response.headers["X-Request-Id"]}] [AUDIT] Opened endpoint #{endpoint.slug} action=workspaces/endpoints#show outcome=succeeded " \
                            "actor=user:#{owner.id} organization_id=#{organization.id} workspace_id=#{workspace.id} endpoint_id=#{endpoint.id}" ])
    end

    it "writes failed sign-ins" do
      sign_out owner
      lines = capture_audit_lines { post "/sign-in", params: { user: { email: owner.email, password: "wrong password!" } } }

      expect(lines).to include(end_with("[AUDIT] Sign-in refused reason=invalid action=users/sessions#create outcome=failed"))
    end

    describe "about people and things" do
      def member = User.find_by!(email: "jane@example.com")

      def invite_and_promote
        membership = create(:membership, organization:, user: create(:user, name: "Jane Doe", email: "jane@example.com"), role: "member")
        capture_audit_lines do
          post "/acme/settings/invitations", params: { invitation: { email: "new.person@example.com", role: "admin" } }
          patch "/acme/settings/members/#{membership.id}", params: { membership: { role: "admin" } }
          delete "/acme/settings/tokens/#{create(:access_token, organization:, user: owner, name: "Jane's laptop").id}"
          get endpoint_path
        end
      end

      it "names them by id, never by email, name or what someone typed" do
        lines = invite_and_promote

        expect([ lines.join("\n"), lines.size ]).to match([ satisfy { |text| !text.match?(/jane|new\.person|Priya|Doe|laptop|Stripe charges|Production/i) }, 4 ])
      end

      it "logs the ids of who and what instead" do
        expect(invite_and_promote.first(2)).to match([ include("Invited a member as admin", "invitation_id=#{organization.invitations.sole.id}"),
                                                       include("Made a member admin", "member_id=#{member.id}") ])
      end
    end
  end

  def capture_audit_lines(&) = capture_log(&).grep(/\[AUDIT\]/)
end
