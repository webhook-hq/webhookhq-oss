require "rails_helper"

RSpec.describe Workspace do
  let(:organization) { create(:organization) }

  it "makes a slug from the name" do
    expect(create(:workspace, organization:, name: "Staging").slug).to eq("staging")
  end

  it "keeps slugs unique within the organization" do
    create(:workspace, organization: create(:organization), name: "Staging")
    team = create(:organization)
    create(:workspace, organization: team, name: "Staging")

    expect(create(:workspace, organization: team, name: "Staging").slug).to eq("staging-2")
  end

  it "rejects slugs used by organization pages" do
    expect(build(:workspace, organization:, name: "Settings", slug: "settings")).not_to be_valid
  end

  it "allows as many workspaces as are needed" do
    3.times { create(:workspace, organization:) }

    expect(build(:workspace, organization:)).to be_valid
  end
end
