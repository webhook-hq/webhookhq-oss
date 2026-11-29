require "rails_helper"

RSpec.describe "Invitations" do
  let(:owner) { create(:user) }
  let(:organization) { create(:organization, name: "Acme", slug: "acme") }

  before { create(:membership, organization:, user: owner, role: "owner") }

  it "invites someone who signs up from the email and joins as a member", :perform_jobs do
    sign_in owner
    visit_app "/acme/settings/members"
    fill_in_field "Email", with: "sam@acme.com"
    choose_option "Role", "Member"
    click_button "Send invitation"
    expect_toast "Invitation sent to sam@acme.com."

    link = ActionMailer::Base.deliveries.last.html_part.body.to_s[%r{https?://[^"\s]+/invitation\?token=[^"\s&]+}]
    Capybara.reset_session! # someone else, in their own browser
    visit link
    expect(page).to have_css("h1", text: "Join Acme")
    click_link "Create an account"
    expect(find_field("Work email").value).to eq "sam@acme.com"
    fill_in_field "Your name", with: "Sam Lee"
    fill_in_field "Password", with: "correct horse battery staple"
    click_button "Create account"
    click_button "Accept invitation"

    expect_toast "Welcome to Acme."
    sam = User.find_by!(email: "sam@acme.com")
    expect([ sam.confirmed?, sam.memberships.map { |m| [ m.organization.slug, m.role ] } ]).to eq [ true, [ [ "acme", "member" ] ] ]
  end
end
