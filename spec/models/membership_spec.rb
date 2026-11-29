require "rails_helper"

RSpec.describe Membership do
  let(:organization) { create(:organization) }
  let!(:owner) { create(:membership, organization:, role: "owner") }

  it "keeps the last owner from stepping down" do
    expect(owner.update(role: "admin")).to be(false)
  end

  it "keeps the last owner from leaving" do
    expect(owner.destroy).to be(false)
  end

  it "lets an owner step down when another owner exists" do
    create(:membership, organization:, role: "owner")

    expect(owner.update(role: "admin")).to be(true)
  end

  it "doesn't add the same user twice" do
    duplicate = build(:membership, organization:, user: owner.user)

    expect(duplicate).not_to be_valid
  end

  describe "permissions" do
    let(:admin) { create(:membership, organization:, role: "admin") }
    let(:member) { create(:membership, organization:, role: "member") }

    it "lets owners manage everyone" do
      expect([ admin, member ].map { |other| other.manageable_by?(owner) }).to all(be(true))
    end

    it "doesn't let admins manage owners" do
      expect(owner.manageable_by?(admin)).to be(false)
    end

    it "lets only owners give the owner role" do
      expect([ owner.assignable_roles, admin.assignable_roles, member.assignable_roles ])
        .to eq([ %w[owner admin member], %w[admin member], [] ])
    end
  end
end
