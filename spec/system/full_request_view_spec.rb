require "rails_helper"

# The event page's views of a request: the JSON tree beside Pretty and Raw, and the Form tab.
RSpec.describe "Full request view" do
  let(:user) { create(:user) }
  let(:organization) { create(:organization, slug: "acme") }
  let(:endpoint) { create(:endpoint, workspace: organization.workspaces.create!(name: "Production", slug: "production"), slug: "acme-stripe") }

  before do
    create(:membership, organization:, user:, role: "owner")
    sign_in user
  end

  def visit_event(event) = visit_app("/acme/production/endpoints/acme-stripe/events/#{event.id}")

  it "opens a JSON body as a tree, expanding and collapsing by keyboard" do
    send_webhook(endpoint, { id: 12_345_678_901_234_567_890, data: { object: { amount: 4900, lines: [ { price: "p_1" } ] } },
                             items: Array.new(250) { |i| { n: i } } })
    EventProcessor.process_batch
    visit_event(endpoint.events.sole)
    click_button "Tree"
    tree = find(".wh-body-tree")
    big_int = tree.has_css?(":scope > .wh-body-tree__root > details > .wh-body-tree__children > .wh-body-tree__row", text: '"id": 12345678901234567890')
    object = tree.find("summary", text: '"object": {2 keys}')
    closed_at_depth_two = tree.has_no_css?(".wh-body-tree__row", text: '"amount": 4900')

    page.execute_script("arguments[0].focus()", object)
    page.driver.browser.keyboard.type(:Enter)
    opened = tree.has_css?(".wh-body-tree__row", text: '"amount": 4900')
    page.driver.browser.keyboard.type(:Space)
    closed = tree.has_no_css?(".wh-body-tree__row", text: '"amount": 4900')
    first_page = tree.all("summary", text: /\A\d+: \{1 key\}\z/).size
    click_button "Show 50 more (50 not shown)"

    expect([ big_int, closed_at_depth_two, opened, closed, first_page ]).to eq [ true, true, true, true, 200 ]
    expect(tree).to have_css("summary", text: "249: {1 key}")
    expect(page).to have_css("summary:focus", text: "200: {1 key}")
  end

  it "opens an XML body as a tree with attributes, text, CDATA and comments" do
    body = %(<?xml version="1.0"?><!-- from Acme --><soap:Envelope xmlns:soap="urn:soap"><soap:Body><Order id="o_1">) +
           %(<Status>paid</Status><Note><![CDATA[<b>rush</b>]]></Note><Lines><Line sku="A"/></Lines></Order></soap:Body></soap:Envelope>)
    event = create(:event, endpoint:, content_type: "application/soap+xml", body:)
    visit_event(event)
    click_button "Tree"
    tree = find(".wh-body-tree")
    shown = [ tree.has_css?(".wh-body-tree__row", text: "<!-- from Acme -->"),
              tree.has_css?("summary", text: %(<soap:Envelope xmlns:soap="urn:soap"> 1 child)),
              tree.has_no_css?(".wh-body-tree__row", text: "<Status>paid</Status>") ]
    order = tree.find("summary", text: %(<Order id="o_1"> 3 children))
    page.execute_script("arguments[0].focus()", order)
    page.driver.browser.keyboard.type(:Enter)

    expect(shown).to eq [ true, true, true ]
    expect(tree).to have_css(".wh-body-tree__row", text: "<Status>paid</Status>")
    expect(tree).to have_css(".wh-body-tree__row", text: "<Note><![CDATA[<b>rush</b>]]></Note>")
  end

  it "shows a form body's fields on the Form tab, and keeps the tab while moving between events" do
    form = create(:event, endpoint:, content_type: "application/x-www-form-urlencoded", body: "MessageStatus=delivered&MessageSid=SM8f2a")
    json = create(:event, endpoint:, event_type: "invoice.paid", received_at: 1.minute.ago)
    visit_event(form)
    find("[role=tab]", text: "Headers").click
    find(".wh-event-row", text: "invoice.paid").click
    headers_kept = page.has_css?("[role=tab][aria-selected=true]", text: "Headers") && page.has_css?(".wh-event__title", text: "invoice.paid")
    find(".wh-event-row", text: form.short_id).click
    find("[role=tab]", text: "Form").click
    find(".wh-event-row", text: "invoice.paid").click
    without_form = page.has_css?("[role=tab][aria-selected=true]", text: "Body") && page.has_no_css?("[role=tab]", text: "Form")
    find(".wh-event-row", text: form.short_id).click

    expect([ headers_kept, without_form ]).to eq [ true, true ]
    expect(page).to have_css("[role=tabpanel]:not([hidden]) tr", text: /MessageStatus\s+delivered/)
  end
end
