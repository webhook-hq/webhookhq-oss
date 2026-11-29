require "rails_helper"

RSpec.describe "Instant bins" do
  it "shows a webhook on an open bin page the moment it's processed, without reloading", :perform_jobs do
    visit_app "/bins/new"
    click_button "Create a bin"
    expect(page).to have_text("Waiting for the first webhook")

    expect(send_webhook(Endpoint.sole, { id: "evt_1", type: "invoice.paid", data: { object: { id: "in_1Hx" } } }).code).to eq "200"
    page.execute_script("window.notReloaded = true")
    EventProcessor.process_batch

    expect(page).to have_css(".wh-event-row", text: "invoice.paid")
    expect(page).to have_text("in_1Hx")
    expect(page).to have_no_text("Edit and send")
    expect(page.evaluate_script("window.notReloaded")).to be true
  end

  it "opens a bin in another browser with the token shown when it was made", :perform_jobs do
    visit_app "/bins/new"
    click_button "Create a bin"
    expect(page).to have_text("Save this token")
    token = find("#bin-token code").text
    bin_path = URI(page.current_url).path
    expect(page.current_url).not_to include("token")

    send_webhook(Endpoint.sole, { id: "evt_1", type: "invoice.paid" })
    EventProcessor.process_batch
    expect(page).to have_css(".wh-event-row", text: "invoice.paid")
    expect(page).to have_css("#bin-token", text: token) # still there after the live update

    Capybara.using_session("another browser") do
      visit_app bin_path
      expect(page).to have_text("Enter this bin's token")
      fill_in_field "Token", with: "not-the-token"
      click_button "Open bin"
      expect_alert "Check it and try again"

      fill_in_field "Token", with: token
      click_button "Open bin"
      expect(page).to have_css(".wh-event-row", text: "invoice.paid")
      expect([ URI(page.current_url).path, page.text ]).to match([ bin_path, exclude(token, "Save this token") ])
    end
  end
end
