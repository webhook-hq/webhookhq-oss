require "rails_helper"

RSpec.describe "Colour scheme" do
  let(:user) { create(:user) }

  before do
    create(:membership, organization: create(:organization, slug: "acme"), user:, role: "owner")
    sign_in user
  end

  it "switches to dark and remembers it in this browser" do
    visit_app "/acme/settings"
    find(".wh-scheme__option--dark").click
    switched = page.has_css?("html[data-color-scheme='dark']")
    visit_app "/acme/settings"

    expect([ switched, page.has_css?("html[data-color-scheme='dark']"), find(".wh-scheme__option--dark")["aria-pressed"] ]).to eq [ true, true, "true" ]
  end
end
