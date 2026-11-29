require "rails_helper"

RSpec.describe Organization do
  it "rejects slugs that clash with app paths" do
    expect(%w[settings auth invitation].map { |slug| build(:organization, slug:).valid? }).to all(be(false))
  end

  it "rejects slugs with characters that don't belong in a URL" do
    expect(build(:organization, slug: "Acme Inc!")).not_to be_valid
  end

  it "locks the slug once it has an endpoint" do
    organization = create(:endpoint).organization

    expect([ organization.update(slug: "renamed"), organization.errors[:slug] ]).to eq([ false, [ "can't change while the organization has endpoints: it's part of their URLs" ] ])
  end

  describe "slug aliases" do
    let(:organization) { create(:organization, slug: "acme") }

    it "keeps the old slug when renamed" do
      organization.update!(slug: "acme-inc")

      expect(organization.slug_aliases.pluck(:slug)).to eq([ "acme" ])
    end

    it "doesn't let another organization take an old slug" do
      organization.update!(slug: "acme-inc")

      expect(build(:organization, slug: "acme")).not_to be_valid
    end

    it "retires the slug when the organization is deleted" do
      organization.destroy!

      expect(build(:organization, slug: "acme")).not_to be_valid
    end

    it "lets an organization go back to its old slug" do
      organization.update!(slug: "acme-inc")

      expect(organization.update(slug: "acme")).to be(true)
    end

    it "skips retired slugs when suggesting one" do
      organization.destroy!

      expect(described_class.available_slug("Acme")).to eq("acme-2")
    end
  end

  describe ".available_slug" do
    it "uses the name when it's free" do
      expect(described_class.available_slug("Priya")).to eq("priya")
    end

    it "adds a number when the slug is taken" do
      create(:organization, slug: "priya")

      expect(described_class.available_slug("Priya")).to eq("priya-2")
    end

    it "avoids reserved words" do
      expect(described_class.available_slug("Settings")).to eq("settings-org")
    end
  end

  it "keeps its stored slug in URLs while a rename is invalid" do
    organization = create(:organization, slug: "acme")
    organization.assign_attributes(slug: "not a slug!")

    expect([ organization.valid?, organization.to_param, organization.errors.full_messages ]).to eq [
      false, "acme", [ "URL can only use lowercase letters, numbers and dashes (not at the start or end)" ]
    ]
  end
end
