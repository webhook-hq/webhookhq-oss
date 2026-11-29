require "rails_helper"

RSpec.describe "Account export and deletion" do
  let(:password) { "correct horse battery staple" }
  let(:user) { build(:user, email: "priya@example.com").tap { |u| u.build_personal_organization && u.save! } }

  before do
    host! app_host
    sign_in user
  end

  describe "export" do
    it "downloads the account as JSON" do
      get "/account/export"

      expect(response.parsed_body).to include("account" => include("email" => "priya@example.com"),
                                              "organizations" => [ include("role" => "owner") ])
    end

    it "includes no secrets" do
      user.prepare_two_factor!
      create(:access_token, organization: user.organizations.sole, user:)
      get "/account/export"

      expect(response.body).not_to include(user.encrypted_password, user.otp_secret, "token_digest")
    end
  end

  describe "deletion" do
    def delete_account(**params)
      post "/account/delete", params: { confirmation: "priya@example.com", current_password: password, **params }
    end

    it "lists what will be deleted" do
      get "/account/delete"

      expect(response.body).to include("Priya&#39;s organization")
    end

    it "deletes the account" do
      delete_account

      expect(User.exists?(user.id)).to be(false)
    end

    it "needs the email typed out" do
      delete_account(confirmation: "nope")

      expect(User.exists?(user.id)).to be(true)
    end

    it "needs the password" do
      delete_account(current_password: "wrong password!")

      expect(User.exists?(user.id)).to be(true)
    end

    it "needs a two-factor code when that's on" do
      user.prepare_two_factor!
      user.enable_two_factor!(current_totp(user))
      delete_account(code: "000000")

      expect(User.exists?(user.id)).to be(true)
    end

    it "doesn't let Devise's DELETE /account skip the checks" do
      delete "/account"

      expect(User.exists?(user.id)).to be(true)
    end
  end

  describe "deleting an organization" do
    let(:organization) { user.organizations.sole }

    def delete_organization(**params)
      delete "/#{organization.slug}/settings", params: { confirmation: organization.slug, current_password: password, **params }
    end

    it "shows what will be deleted before confirming" do
      get "/#{organization.slug}/settings/delete"

      expect(response.body).to include("1 workspace (Default)", "You&#39;re the only member.")
    end

    it "shows the confirmation page to owners only" do
      admin = create(:user)
      create(:membership, organization:, user: admin, role: "admin")
      sign_in admin
      get "/#{organization.slug}/settings/delete"

      expect(response).to redirect_to("http://#{app_host}/#{organization.slug}/settings")
    end

    it "deletes it with its workspaces" do
      delete_organization

      expect([ Organization.exists?(organization.id), Workspace.exists?(organization_id: organization.id) ]).to eq([ false, false ])
    end

    it "needs the name typed out" do
      delete_organization(confirmation: "other")

      expect(Organization.exists?(organization.id)).to be(true)
    end

    it "is for owners only" do
      admin = create(:user)
      create(:membership, organization:, user: admin, role: "admin")
      sign_in admin
      delete_organization

      expect(Organization.exists?(organization.id)).to be(true)
    end

    it "emails the other members", :perform_jobs do
      create(:membership, organization:, user: create(:user, email: "sam@example.com"), role: "member")
      delete_organization

      expect(ActionMailer::Base.deliveries.map(&:to)).to include([ "sam@example.com" ])
    end
  end
end
