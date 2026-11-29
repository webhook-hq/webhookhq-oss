require "rails_helper"

RSpec.describe "Sign-up" do
  def link_in_last_email(path)
    ActionMailer::Base.deliveries.last.html_part.body.to_s[%r{https?://[^"\s]+#{Regexp.escape(path)}[^"\s]*}].gsub("&amp;", "&")
  end

  it "takes a new user from sign-up through confirmation to a set-up organization", :perform_jobs, :terms do
    visit_app "/sign-up"
    fill_in_field "Your name", with: "Priya Raman"
    fill_in_field "Work email", with: "priya@acme.com"
    fill_in_field "Password", with: "correct horse battery staple"
    click_button "Create account"
    expect(page).to have_css("h1", text: "Create your account") # the terms box is required
    expect(User.count).to eq(0)

    check "I agree to the Terms of Service and Privacy Policy."
    click_button "Create account"
    expect(page).to have_text(/confirm/i)
    expect(User.find_by!(email: "priya@acme.com").consents.sole.text).to eq("I agree to the Terms of Service and Privacy Policy.")

    visit link_in_last_email("/confirmation")
    sign_in User.find_by!(email: "priya@acme.com")

    expect(page).to have_css("h1", text: "Set up your organization")
    fill_in_field "Organization name", with: "Acme"
    fill_in_field "Invite your teammates", with: "sam@acme.com"
    click_button "Continue"

    expect_toast "Acme is ready, and invitations are on their way to sam@acme.com."
    organization = Organization.find_by!(name: "Acme")
    expect(organization.invitations.pluck(:email)).to eq [ "sam@acme.com" ]
  end
end
