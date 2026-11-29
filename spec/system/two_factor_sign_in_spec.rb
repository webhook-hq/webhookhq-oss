require "rails_helper"

RSpec.describe "Two-factor sign-in" do
  let(:user) { create(:user, :two_factor) }

  before { create(:membership, organization: create(:organization, slug: "acme"), user:, role: "owner") }

  it "asks for the authenticator code after the password and refuses a wrong one" do
    sign_in user
    expect(page).to have_css("h1", text: "Enter your code")

    fill_in_field "Code", with: "000000"
    click_button "Verify"
    expect(page).to have_css("h1", text: "Enter your code")
    expect(page).to have_css(".wh-alert, .wh-message--inline[role=alert]", text: /code/i)

    travel 31.seconds do # a fresh code, so it isn't the one the factory already used
      fill_in_field "Code", with: ROTP::TOTP.new(user.otp_secret).now
      click_button "Verify"
      expect(page).to have_no_current_path(%r{\A/sign-in})
    end
    expect(page).to have_css(".wh-app, .wh-main")
  end
end
