require "rails_helper"

RSpec.describe AccessToken do
  let(:organization) { create(:organization) }
  let(:token) { create(:access_token, organization:) }

  it "starts with whq_ and carries a checksum" do
    expect(described_class.valid_format?(token.token)).to be(true)
  end

  it "stores only a digest" do
    expect(token.token_digest).to eq(Digest::SHA256.hexdigest(token.token))
  end

  it "authenticates the raw token" do
    expect(described_class.authenticate(token.token)).to eq(token)
  end

  it "rejects a token with a bad checksum without querying" do
    forged = token.token[0..-2] + (token.token[-1] == "a" ? "b" : "a")

    expect(described_class.authenticate(forged)).to be_nil
  end

  it "rejects an expired token" do
    token.update!(expires_at: 1.minute.ago)

    expect(described_class.authenticate(token.token)).to be_nil
  end

  it "records when it was last used, at most once a minute" do
    described_class.authenticate(token.token)
    first = token.reload.last_used_at
    described_class.authenticate(token.token)

    expect(token.reload.last_used_at).to eq(first)
  end

  it "only belongs to members" do
    expect(build(:access_token, organization:, user: create(:user))).not_to be_valid
  end

  it "is deleted with the member's membership" do
    membership = create(:membership, organization:, role: "member")
    create(:access_token, organization:, user: membership.user)
    create(:membership, organization:, role: "owner")

    expect { membership.destroy }.to change(described_class, :count).by(-1)
  end
end
