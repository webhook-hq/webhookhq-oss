require "rails_helper"

RSpec.describe "Account settings" do
  let(:user) { create(:user) }

  before do
    host! app_host
    sign_in user
  end

  it "lives inside the app" do
    get "/account/edit"

    expect(response.body).to include('class="wh-header"', "Account settings")
  end

  it "shows notices as toasts under the top bar" do
    patch "/account/preferences", params: { user: { time_zone: "Europe/Berlin" } }
    follow_redirect!

    toast = Nokogiri::HTML(response.body).at_css(".wh-header .wh-toasts .wh-message--toast.wh-message--success")
    expect([ toast&.[]("role"), toast&.at_css("button")&.[]("aria-label") ]).to eq [ "status", "Dismiss" ]
  end

  it "shows errors inline at the top of the page, above the page header" do
    post "/account/delete", params: { confirmation: "someone-else@example.com" }

    page = Nokogiri::HTML(response.body)
    alert = page.at_css(".wh-main > .wh-message--inline.wh-message--error:first-child:has(+ .wh-page-header)")
    expect([ alert&.[]("role"), alert&.text&.squish, page.css(".wh-toasts .wh-message").size ])
      .to eq [ "alert", "Your account wasn't deleted: the email, password or code didn't match.", 0 ]
  end

  it "changes the name without the current password" do
    put "/account", params: { user: { name: "Priya S.", email: user.email } }

    expect(user.reload.name).to eq("Priya S.")
  end

  it "needs the current password to change the email" do
    put "/account", params: { user: { name: user.name, email: "new@example.com" } }

    expect(user.reload.unconfirmed_email).to be_nil
  end

  it "needs the current password to change the password" do
    expect { put "/account", params: { user: { password: "a brand new password" } } }.not_to(change { user.reload.encrypted_password })
  end

  it "groups settings into profile, security, preferences and data" do
    get "/account/edit"

    expect(response.body).to include(">Profile</h2>", ">Security</h2>", ">Preferences</h2>", ">Your data</h2>", "Change password")
  end

  it "manages two-factor authentication on its own page" do
    user.prepare_two_factor!
    user.enable_two_factor!(current_totp(user))
    get "/account/two-factor"

    expect(response.body).to include("New recovery codes", "Turn off two-factor authentication")
  end
end
