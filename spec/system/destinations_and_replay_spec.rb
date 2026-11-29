require "rails_helper"

RSpec.describe "Destinations and replay" do
  let(:user) { create(:user) }
  let(:organization) { create(:organization, slug: "acme") }
  let(:workspace) { organization.workspaces.create!(name: "Production", slug: "production") }
  let!(:endpoint) { workspace.endpoints.create!(name: "Stripe", slug: "stripe", organization:) }

  before do
    create(:membership, organization:, user:, role: "owner")
    sign_in user
  end

  it "adds a destination with header rows added and removed in the browser" do
    visit_app "/acme/production/endpoints/stripe/edit"
    within(find_field("Destination URL").ancestor("form")) do
      fill_in_field "Destination URL", with: "https://api.example.com/in"
      fill_in_field "Name (optional)", with: "Orders API"
      all(:field, "Header name").last.send_keys("X-Api-Key")
      all(:field, "Header value").last.send_keys("k3y")
      2.times { click_button "Add header" }
      all(:field, "Header name").last.send_keys("X-Unwanted")
      all(:button, "Remove header").last.click
      all(:field, "Header name").last.send_keys("X-Team")
      all(:field, "Header value").last.send_keys("payments")
      click_button "Start forwarding"
    end

    expect(page).to have_css(".wh-message--toast")
    expect(endpoint.destinations.sole.slice(:name, :url, :header_pairs)).to eq(
      "name" => "Orders API", "url" => "https://api.example.com/in",
      "header_pairs" => [ { "name" => "X-Api-Key", "value" => "k3y" }, { "name" => "X-Team", "value" => "payments" } ]
    )
  end

  it "grows a text area with its text without leaving a measuring textarea on the page" do
    visit_app "/acme/production/endpoints/stripe/edit"
    body = find("textarea.wh-textarea--fit")
    empty = body.evaluate_script("this.offsetHeight")
    body.send_keys(*Array.new(8) { [ "<Message>Thanks</Message>", :enter ] }.flatten)

    expect([ body.evaluate_script("this.offsetHeight") > empty, page.has_no_css?("textarea[name='hiddenTextarea']", visible: :all) ]).to eq [ true, true ]
  end

  it "edits an event and sends it to a destination", :perform_jobs do
    endpoint.destinations.create!(name: "Orders API", url: "https://api.example.com/in", organization:)
    send_webhook(endpoint, { type: "charge.succeeded", amount: 4900 })
    EventProcessor.process_batch
    sent = stub_request(:post, "https://api.example.com/in").with(body: '{"type":"charge.succeeded","amount":0}').to_return(status: 200)

    visit_app "/acme/production/endpoints/stripe"
    find(".wh-event-row").click
    click_link "Edit and send"
    find("label.wh-choice", text: "A destination").click
    fill_in_field "Body", with: '{"type":"charge.succeeded","amount":0}'
    click_button "Send"

    expect_toast "Sending your edited request."
    expect(page).to have_css(".wh-delivery", text: "Orders API")
    expect(sent).to have_been_requested

    visit_app "/acme/production/endpoints/stripe"
    find(".wh-event-row").click
    find(".wh-delivery__summary", text: "Edited replay").click
    within(".wh-delivery__request") do
      expect(page).to have_css(".wh-delivery__request-line", text: %r{POST\s+https://api.example.com/in})
      expect(page).to have_no_css(".wh-kv", visible: true)
      find("summary", text: /Headers \(\d+\)/).click
      expect(page).to have_css(".wh-kv th", text: "Idempotency-Key")
      click_button "Raw"
      expect(page).to have_css(".wh-code--body", text: '{"type":"charge.succeeded","amount":0}')
    end
    expect(page).to have_css(".wh-delivery__response", text: "HTTP 200")
  end
end
