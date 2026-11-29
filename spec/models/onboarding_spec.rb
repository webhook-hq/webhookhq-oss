require "rails_helper"

RSpec.describe Onboarding do
  let(:user) { build(:user, email: "priya@acme.co.uk", name: "Priya Raman").tap { |u| u.build_personal_organization && u.save! } }
  let(:organization) { user.organizations.sole }

  def onboarding(**attributes) = described_class.new(user:, organization:, **attributes)

  it "suggests the company from a work email" do
    expect(onboarding.organization_name).to eq("Acme")
  end

  it "keeps the current name for personal email addresses" do
    user.update_column(:email, "priya@gmail.com") # rubocop:disable Rails/SkipsModelValidations

    expect(onboarding.organization_name).to eq("Priya's organization")
  end

  it "renames the organization and its URL" do
    onboarding(organization_name: "Acme Payments").save

    expect(organization.reload).to have_attributes(name: "Acme Payments", slug: "acme-payments")
  end

  it "starts the organization in the browser's time zone" do
    onboarding(time_zone: "Asia/Kolkata").save

    expect(organization.reload.time_zone).to eq("Asia/Kolkata")
  end

  it "finishes onboarding" do
    onboarding.save

    expect(user.reload.onboarding_pending).to be(false)
  end

  it "invites teammates" do
    onboarding(invite_emails: "sam@acme.co.uk, lee@acme.co.uk").save

    expect(organization.reload.invitations).to contain_exactly(have_attributes(email: "sam@acme.co.uk"), have_attributes(email: "lee@acme.co.uk"))
  end

  it "rejects addresses that don't look like email" do
    expect(onboarding(invite_emails: "sam@acme.co.uk, not-an-email")).not_to be_valid
  end

  it "ignores the user's own address" do
    expect(onboarding(invite_emails: "priya@acme.co.uk, sam@acme.co.uk").emails).to eq([ "sam@acme.co.uk" ])
  end
end
