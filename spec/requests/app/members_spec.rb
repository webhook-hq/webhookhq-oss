require "rails_helper"

RSpec.describe "Members and invitations", :perform_jobs do
  let(:owner) { create(:user, name: "Priya Raman") }
  let(:organization) { create(:organization, slug: "acme", name: "Acme") }
  let(:members_path) { "/acme/settings/members" }

  before do
    create(:workspace, organization:, slug: "default")
    create(:membership, organization:, user: owner, role: "owner")
    host! app_host
    sign_in owner
  end

  def invite(email = "sam@example.com", role: "member")
    post "/acme/settings/invitations", params: { invitation: { email:, role: } }
  end

  it "lists members and pending invitations" do
    invite
    get members_path

    expect(response.body).to include("Priya Raman", "sam@example.com", "1 member, and 1 pending invitation")
  end

  it "emails an invitation link to the app" do
    invite

    expect(ActionMailer::Base.deliveries.last)
      .to have_attributes(to: [ "sam@example.com" ], subject: "Priya Raman invited you to join Acme on WebhookHQ",
                          text_part: have_attributes(decoded: include("http://#{app_host}/invitation?token=")))
  end

  describe "email limits (EmailQuota)" do
    around do |example|
      original = Rails.cache
      Rails.cache = ActiveSupport::Cache::MemoryStore.new
      example.run
    ensure
      Rails.cache = original
    end

    it "sends at most 30 invitations an hour per member, explaining on the form" do
      Rails.cache.write("email-quota/invitations/user/#{owner.id}", 30, raw: true)
      invite

      expect([ response.status, response.body.include?(CGI.escapeHTML(Organizations::InvitationsController::EMAILS_LIMITED)), organization.invitations.count,
               ActionMailer::Base.deliveries.size ]).to eq([ 422, true, 0, 0 ])
    end

    it "sends at most 60 an hour from the organization, resends included" do
      invite
      Rails.cache.write("email-quota/invitations/organization/#{organization.id}", 60, raw: true)
      post "/acme/settings/invitations/#{organization.invitations.sole.id}/resend"

      expect([ flash[:alert], ActionMailer::Base.deliveries.size ]).to eq([ Organizations::InvitationsController::EMAILS_LIMITED, 1 ])
    end
  end

  it "doesn't let admins invite owners" do
    admin = create(:user)
    create(:membership, organization:, user: admin, role: "admin")
    sign_in admin
    invite(role: "owner")

    expect(organization.invitations).to be_empty
  end

  it "doesn't let members invite" do
    member = create(:user)
    create(:membership, organization:, user: member, role: "member")
    sign_in member
    invite

    expect(organization.invitations).to be_empty
  end

  it "revokes an invitation" do
    invite
    delete "/acme/settings/invitations/#{organization.invitations.sole.id}"

    expect(organization.invitations).to be_empty
  end

  it "changes a member's role" do
    membership = create(:membership, organization:, role: "member")
    patch "#{members_path}/#{membership.id}", params: { membership: { role: "admin" } }

    expect(membership.reload.role).to eq("admin")
  end

  it "doesn't let admins demote owners" do
    admin = create(:user)
    create(:membership, organization:, user: admin, role: "admin")
    sign_in admin
    patch "#{members_path}/#{organization.memberships.find_by(user: owner).id}", params: { membership: { role: "member" } }

    expect(organization.memberships.find_by(user: owner).role).to eq("owner")
  end

  it "removes a member" do
    membership = create(:membership, organization:, role: "member")
    delete "#{members_path}/#{membership.id}"

    expect(Membership.exists?(membership.id)).to be(false)
  end

  it "lets a member leave" do
    member = create(:user)
    membership = create(:membership, organization:, user: member, role: "member")
    sign_in member

    expect { delete "#{members_path}/#{membership.id}" }.to change(member.memberships, :count).to(0)
  end

  it "keeps the last owner" do
    delete "#{members_path}/#{organization.memberships.find_by(user: owner).id}"

    expect(organization.memberships.owner.count).to eq(1)
  end

  it "doesn't reach members of another organization" do
    stranger = create(:membership, organization: create(:organization), role: "member")
    delete "#{members_path}/#{stranger.id}"

    expect(response).to have_http_status(:not_found)
  end
end
