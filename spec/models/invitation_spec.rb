require "rails_helper"

RSpec.describe Invitation do
  let(:organization) { create(:organization) }

  it "stores only a digest of the token" do
    invitation = create(:invitation, organization:)

    expect(invitation.token_digest).to eq(Digest::SHA256.hexdigest(invitation.token))
  end

  it "is found by its token" do
    invitation = create(:invitation, organization:)

    expect(described_class.find_by_token(invitation.token)).to eq(invitation)
  end

  it "normalizes the email" do
    expect(create(:invitation, organization:, email: " Sam@Example.COM ").email).to eq("sam@example.com")
  end

  it "doesn't invite the same email twice" do
    create(:invitation, organization:, email: "sam@example.com")

    expect(build(:invitation, organization:, email: "SAM@example.com")).not_to be_valid
  end

  it "doesn't invite an existing member" do
    create(:membership, organization:, user: create(:user, email: "sam@example.com"))

    expect(build(:invitation, organization:, email: "sam@example.com")).not_to be_valid
  end

  describe "#renew!" do
    let(:invitation) { create(:invitation, organization:) }

    it "invalidates the old link" do
      old_token = invitation.token
      invitation.renew!

      expect(described_class.find_by_token(old_token)).to be_nil
    end

    it "restarts the expiry" do
      invitation
      travel_to(3.days.from_now) do # compared inside, on the same (rounded) clock renew! saw
        invitation.renew!

        expect(invitation.expires_at).to eq(Invitation::EXPIRES_IN.from_now)
      end
    end
  end

  describe "#accept!" do
    let(:invitation) { create(:invitation, organization:, email: "sam@example.com", role: "admin") }

    let(:sam) { create(:user, email: "sam@example.com") }

    it "adds the user with the invited role" do
      expect(invitation.accept!(sam)).to have_attributes(organization:, role: "admin", user: sam)
    end

    it "deletes the invitation" do
      invitation.accept!(sam)

      expect(described_class.exists?(invitation.id)).to be(false)
    end

    it "refuses a user with another email" do
      expect { invitation.accept!(create(:user, email: "eve@example.com")) }.to raise_error(ArgumentError)
    end
  end
end
