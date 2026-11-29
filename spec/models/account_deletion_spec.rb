require "rails_helper"

RSpec.describe AccountDeletion do
  let(:user) { build(:user).tap { |u| u.build_personal_organization && u.save! } }
  let!(:personal) { user.organizations.sole }
  let(:deletion) { described_class.new(user) }

  it "deletes organizations where the user is the only member" do
    deletion.call

    expect(Organization.exists?(personal.id)).to be(false)
  end

  it "deletes the user and their sign-in data" do
    user.identities.create!(provider: "github", uid: "1")
    deletion.call

    expect([ User.exists?(user.id), Identity.exists?(user_id: user.id) ]).to eq([ false, false ])
  end

  it "leaves shared organizations, which keep their data" do
    shared = create(:organization)
    create(:membership, organization: shared, role: "owner")
    create(:membership, organization: shared, user:, role: "member")
    deletion.call

    expect(shared.reload.memberships.count).to eq(1)
  end

  it "is blocked while the user is the only owner of an organization others use" do
    create(:membership, organization: personal, role: "member")

    expect([ deletion.possible?, deletion.call ]).to eq([ false, false ])
  end

  it "isn't blocked when another owner remains" do
    create(:membership, organization: personal, role: "owner")

    expect(deletion.organizations_to_leave).to eq([ personal ])
  end

  it "emails a confirmation", :perform_jobs do
    deletion.call

    expect(ActionMailer::Base.deliveries.last).to have_attributes(to: [ user.email ], subject: "Your WebhookHQ account was deleted")
  end
end
