require "rails_helper"

RSpec.describe User do
  it "requires a 12-character password" do
    user = build(:user, password: "short-pass1")

    expect(user).not_to be_valid
  end

  describe "#build_personal_organization" do
    let(:user) { build(:user, name: "Priya Raman") }

    before do
      user.build_personal_organization
      user.save!
    end

    it "creates an organization named after the user, owned by them" do
      expect(user.memberships.sole).to have_attributes(role: "owner", organization: have_attributes(name: "Priya's organization", slug: "priya"))
    end

    it "creates a Default workspace" do
      expect(user.organizations.sole.workspaces.map(&:slug)).to eq([ "default" ])
    end
  end
end
