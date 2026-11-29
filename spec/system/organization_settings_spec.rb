require "rails_helper"

RSpec.describe "Organization settings" do
  let(:user) { create(:user) }
  let(:organization) { create(:organization, name: "Acme", slug: "acme") }

  before do
    create(:membership, organization:, user:, role: "owner")
    sign_in user
  end

  it "saves changes made in the Ant Design fields" do
    visit_app "/acme/settings"
    fill_in_field "Organization name", with: "Acme Inc"
    choose_option "Time zone", "Kolkata"
    click_button "Save changes"

    expect_toast "Organization settings saved."
    expect(organization.reload.slice(:name, :time_zone)).to eq("name" => "Acme Inc", "time_zone" => "Asia/Kolkata")
  end

  it "shows what's wrong and keeps the typed value when saving fails" do
    visit_app "/acme/settings"
    fill_in_field "URL", with: "Not a slug!"
    click_button "Save changes"

    expect([ find(".wh-alert").text, find_field("URL").value, organization.reload.slug ])
      .to eq [ "Please fix this:\nURL can only use lowercase letters, numbers and dashes (not at the start or end)", "not a slug!", "acme" ]
  end
end
