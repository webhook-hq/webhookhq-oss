require "rails_helper"

# Each prefixed Stimulus controller (whq-) connects and acts
# on the elements its views point at.
RSpec.describe "Stimulus controllers" do
  # The spec server isn't a secure context, so there's no navigator.clipboard; record what would
  # have been copied.
  def stub_clipboard
    page.execute_script(<<~JS)
      Object.defineProperty(navigator, "clipboard", { value: { writeText: async (text) => { window.copied = text } } })
    JS
  end

  describe "in the app" do
    let(:user) { create(:user) }
    let(:organization) { create(:organization, slug: "acme") }

    before do
      create(:membership, organization:, user:, role: "owner")
      organization.workspaces.create!(name: "Production", slug: "production")
      sign_in user
    end

    it "closes a toast, copies, and switches tabs and body views on an event" do
      visit_app "/acme/production/endpoints/new"
      fill_in_field "Name", with: "Stripe"
      click_button "Create endpoint"
      find(".wh-message--toast").click_button("Dismiss")
      expect(page).to have_no_css(".wh-message--toast", wait: 1) # well before it would fade on its own

      endpoint = Endpoint.find_by!(name: "Stripe")
      send_webhook(endpoint, { type: "invoice.paid", id: "in_1Hx" })
      EventProcessor.process_batch
      visit_app "/acme/production/endpoints/#{endpoint.slug}/events/#{endpoint.events.sole.id}"
      stub_clipboard
      click_button "Copy body"
      expect(page).to have_button("Copied")
      copied = page.evaluate_script("window.copied")

      click_button "Raw"
      raw_shown = page.has_css?("pre.wh-code--body:not([hidden])", text: '{"type":"invoice.paid","id":"in_1Hx"}')
      find("[role=tab]", text: "Headers").click

      expect([ copied, raw_shown ]).to eq [ '{"type":"invoice.paid","id":"in_1Hx"}', true ]
      expect(page).to have_css("[role=tabpanel]:not([hidden]) th", text: "Content-Type")
    end
  end
end
