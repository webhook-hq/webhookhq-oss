require "rails_helper"

RSpec.describe "Viewing events" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:workspace) { create(:workspace, organization:, slug: "production") }
  let(:endpoint) { create(:endpoint, workspace:, slug: "acme-stripe") }
  let(:user) { create(:user) }
  let(:endpoint_path) { "/acme/production/endpoints/acme-stripe" }

  before do
    create(:membership, organization:, user:, role: "member")
    host! app_host
    sign_in user
  end

  it "lists events, newest first, with the newest open" do
    create(:event, endpoint:, path: "older", received_at: 2.minutes.ago)
    create(:event, endpoint:, path: "newer", received_at: 1.minute.ago)
    get endpoint_path

    expect(response.body.index("/newer")).to be < response.body.index("/older")
  end

  it "pretty-prints a JSON body" do
    create(:event, endpoint:)
    get endpoint_path

    expect(response.body).to include('<span class="wh-json-key">&quot;amount&quot;</span>: <span class="wh-json-number">4900</span>')
  end

  it "shows one event in full" do
    event = create(:event, endpoint:, query_string: "shop=acme")
    get "#{endpoint_path}/events/#{event.id}"

    expect(response.body).to include("Stripe-Signature", "shop", "Copy as cURL")
  end

  describe "the request's views" do
    def tabs = Nokogiri::HTML(response.body).css("[role=tab]").map { |tab| tab.text.squish }
    def form_rows = Nokogiri::HTML(response.body).css("[role=tabpanel] .wh-kv tr").map { |row| row.css("th, td").map { |cell| cell.text.squish } }
    def body_views = Nokogiri::HTML(response.body).css(".wh-body [role=group] button").map(&:text)

    it "shows a form body's fields on a Form tab" do
      event = create(:event, endpoint:, content_type: "application/x-www-form-urlencoded",
                             body: "MessageStatus=delivered&MessageSid=SM8f2a", headers: { "Content-Type" => "application/x-www-form-urlencoded" })
      get "#{endpoint_path}/events/#{event.id}"

      expect([ tabs, form_rows.first(2) ]).to eq [ [ "Body", "Form 2", "Headers 1", "Query 0" ], [ %w[MessageStatus delivered], %w[MessageSid SM8f2a] ] ]
    end

    it "shows uploads in a multipart body by name and size" do
      body = "--b1\r\nContent-Disposition: form-data; name=\"invoice\"; filename=\"in_1.pdf\"\r\n\r\n%PDF\r\n--b1--\r\n"
      event = create(:event, endpoint:, content_type: "multipart/form-data; boundary=b1", body:)
      get "#{endpoint_path}/events/#{event.id}"

      expect(form_rows).to include([ "invoice", "File in_1.pdf · 4 B" ])
    end

    it "offers the tree beside Pretty and Raw for JSON, without a Form tab" do
      event = create(:event, endpoint:)
      get "#{endpoint_path}/events/#{event.id}"

      expect([ tabs, body_views ]).to eq [ [ "Body", "Headers 2", "Query 0" ], %w[Pretty Tree Raw] ]
    end

    def xml_event(body, content_type: "application/xml")
      create(:event, endpoint:, content_type:, body:, headers: { "Content-Type" => content_type.to_s })
    end
    def note = Nokogiri::HTML(response.body).at_css(".wh-body__note")&.text&.squish

    it "shows an XML body pretty, coloured, with the tree beside it" do
      event = xml_event(%(<?xml version="1.0"?><Response><Message to="+1555">Hi</Message></Response>), content_type: "text/xml; charset=utf-8")
      get "#{endpoint_path}/events/#{event.id}"

      expect([ body_views, response.body ]).to match [ %w[Pretty Tree Raw], include(%(<span class="wh-xml-attr">to</span>), "  <span class=\"wh-xml-tag\">&lt;Message</span>") ]
    end

    it "shows invalid XML as sent, with a note and no tree" do
      event = xml_event("<Response><Message>", content_type: "application/soap+xml")
      get "#{endpoint_path}/events/#{event.id}"

      expect([ body_views, note ]).to eq [ %w[Pretty Raw], "This body isn't valid XML, so it isn't formatted. Raw shows it as sent." ]
    end

    it "never expands or resolves entities in an XML body" do
      secret = Tempfile.new("xxe").tap { |file| file.write("TOP-SECRET-MARKER") && file.flush }
      event = xml_event(%(<?xml version="1.0"?><!DOCTYPE r [<!ENTITY xxe SYSTEM "file://#{secret.path}"><!ENTITY a "aaaa">]><r>&xxe;&a;</r>))
      get "#{endpoint_path}/events/#{event.id}"

      expect([ body_views, note, response.body.include?("TOP-SECRET-MARKER") ])
        .to eq [ %w[Pretty Raw], "This XML has a DOCTYPE, which WebhookHQ doesn't process, so it isn't formatted. Raw shows it as sent.", false ]
    end

    it "offers no tree for a body that isn't JSON" do
      event = create(:event, endpoint:, content_type: "text/plain", body: "hello")
      get "#{endpoint_path}/events/#{event.id}"

      expect(body_views).to eq %w[Pretty Raw]
    end
  end

  it "keeps another endpoint's events out" do
    other = create(:event, endpoint: create(:endpoint, workspace:))
    get "#{endpoint_path}/events/#{other.id}"

    expect(response).to have_http_status(:not_found)
  end

  it "subscribes the page to live updates" do
    create(:event, endpoint:)
    get endpoint_path

    expect(response.body).to include("turbo-cable-stream-source", 'name="turbo-refresh-method" content="morph"')
  end

  it "filters the list by a search" do
    create(:event, endpoint:, event_type: "invoice.paid")
    create(:event, endpoint:, event_type: "charge.refunded")
    get endpoint_path, params: { q: "refunded" }

    expect(response.body).to include("charge.refunded").and(include("1 event found"))
  end

  it "says when nothing matches" do
    create(:event, endpoint:)
    get endpoint_path, params: { q: "nothing-like-this" }

    expect(response.body).to include("No events match")
  end

  it "pages back through older events" do
    create_list(:event, 51, endpoint:)
    get endpoint_path

    expect(response.body).to include("Load older")
  end
end
