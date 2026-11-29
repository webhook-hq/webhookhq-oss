require "rails_helper"

# Flash messages in the app: errors inline at the top of the page until dismissed, notices as a
# toast at the top centre, under the top bar, that fades on its own.
RSpec.describe "Flash messages" do
  let(:user) { create(:user) }

  # Where an element sits in the viewport, and the viewport's size.
  def box(selector)
    page.evaluate_script(<<~JS)
      (() => {
        const rect = document.querySelector(#{selector.to_json}).getBoundingClientRect()
        return { top: rect.top, bottom: rect.bottom, left: rect.left, right: rect.right, viewport_width: window.innerWidth, viewport_height: window.innerHeight }
      })()
    JS
  end

  it "shows an error inline at the top of the page, above the page header, until it's dismissed" do
    sign_in user
    visit_app "/account/delete"
    fill_in_field "Type your email to confirm", with: "someone-else@example.com"
    fill_in_field "Current password", with: "correct horse battery staple"
    click_button "Delete my account"

    alert = find(".wh-main > .wh-message--inline[role=alert]", text: "Your account wasn't deleted")
    expect(page).to have_css(".wh-main > .wh-message--inline + .wh-page-header")
    expect(page).to have_no_css(".wh-toasts .wh-message")
    header, message = box(".wh-header"), box(".wh-message--inline")
    expect(message["top"]).to be_between(header["bottom"], message["viewport_height"] / 3) # visible without scrolling

    sleep 6 # longer than a notice stays
    expect(alert).to be_visible

    within(alert) { click_button "Dismiss" }
    expect(page).to have_no_css(".wh-message")
  end

  it "shows a notice as a toast at the top centre that fades, waiting while it's hovered" do
    organization = create(:organization, name: "Acme", slug: "acme")
    create(:membership, organization:, user:, role: "owner")
    sign_in user
    visit_app "/acme/settings"
    click_button "Save changes"

    toast = find(".wh-header .wh-toasts .wh-message--toast[role=status]", text: "Organization settings saved.")
    expect(page).to have_no_css(".wh-main .wh-message")
    header, message = box(".wh-header"), box(".wh-message--toast")
    expect(message["top"]).to be_between(header["bottom"], header["bottom"] + 24)
    expect((message["left"] + message["right"]) / 2).to be_within(2).of(message["viewport_width"] / 2)

    toast.hover
    sleep 6 # it would have faded by now
    expect(toast).to be_visible

    find("h1").hover
    expect(page).to have_no_css(".wh-message--toast", wait: 8)
  end

  it "closes a toast with its dismiss button" do
    organization = create(:organization, name: "Acme", slug: "acme")
    create(:membership, organization:, user:, role: "owner")
    sign_in user
    visit_app "/acme/settings"
    click_button "Save changes"

    within(".wh-message--toast") { click_button "Dismiss" }
    expect(page).to have_no_css(".wh-message--toast", wait: 1) # well before it would fade on its own
  end
end
