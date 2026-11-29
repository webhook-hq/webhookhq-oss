require "rails_helper"

RSpec.describe "Live events" do
  let(:user) { create(:user) }
  let(:organization) { create(:organization, slug: "acme") }

  before do
    create(:membership, organization:, user:, role: "owner")
    organization.workspaces.create!(name: "Production", slug: "production")
    sign_in user
  end

  it "shows a webhook the moment it's processed, without reloading, and opens it", :perform_jobs do
    visit_app "/acme/production/endpoints/new"
    fill_in_field "Name", with: "Stripe production"
    click_button "Create endpoint"
    expect(page).to have_css("h1", text: "Stripe production")
    endpoint = Endpoint.find_by!(name: "Stripe production")

    expect(send_webhook(endpoint, { id: "evt_1", type: "invoice.paid", data: { object: { id: "in_1Hx" } } }, "Stripe-Signature" => "t=1,v1=abc").code).to eq "200"
    page.execute_script("window.notReloaded = true")
    EventProcessor.process_batch

    expect(page).to have_css(".wh-event-row", text: "invoice.paid")
    expect(page.evaluate_script("window.notReloaded")).to be true
    find(".wh-event-row", text: "invoice.paid").click
    expect(page).to have_text("in_1Hx")
  end
end
