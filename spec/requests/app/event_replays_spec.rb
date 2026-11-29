require "rails_helper"

RSpec.describe "Edit and replay" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:endpoint) { create(:endpoint, workspace: create(:workspace, organization:, slug: "production"), slug: "stripe") }
  let!(:event) { create(:event, endpoint:, path: "hooks", body: '{"type":"charge.succeeded","amount":4900}') }
  let(:user) { create(:user) }
  let(:replay_path) { "/acme/production/endpoints/stripe/events/#{event.id}/replay" }

  before do
    create(:membership, organization:, user:, role: "owner")
    host! app_host
    sign_in user
  end

  def send_edit(**attributes)
    post replay_path, params: { edited_request: { http_method: "POST", path: "hooks", query: "", body: '{"type":"charge.succeeded","amount":0}',
                                                  header_pairs: [ { name: "Content-Type", value: "application/json" } ], **attributes } }
  end

  it "prefills the form from the captured event" do
    get "#{replay_path}/new"

    expect(response.body).to include("Edit and send", "charge.succeeded", "Stripe-Signature")
  end

  it "sends the edited request to a URL and records it in the event's deliveries" do
    stub_request(:post, "https://staging.example.com/webhooks/hooks").with(body: '{"type":"charge.succeeded","amount":0}').to_return(status: 500, body: "boom")
    perform_enqueued_jobs { send_edit(target: "url", url: "https://staging.example.com/webhooks") }

    expect([ Delivery.sole.state, Delivery.sole.last_status, Delivery.sole.request["url"] ]).to eq([ "failed", 500, "https://staging.example.com/webhooks" ])
  end

  it "sends to a destination with its headers" do
    destination = create(:destination, endpoint:, url: "https://api.example.com/in", headers: { "X-Api-Key" => "k3y" })
    stub_request(:post, "https://api.example.com/in/hooks").with(headers: { "X-Api-Key" => "k3y" }).to_return(status: 200)
    perform_enqueued_jobs { send_edit(target: "destination", destination_id: destination.id) }

    expect(Delivery.sole.state).to eq("succeeded") # the stub only matches with the destination's header
  end

  describe "the request an edited replay sent, on the event page" do
    def sent_line = "PUT https://hook:•••@api.example.com/in/hooks?token=•••&mode=•••"
    def sent_pairs = { "Content-Type" => "application/json", "X-Shop" => "acme", "Stripe-Signature" => "t=1,v1=s1gn", "Authorization" => "Bearer s3cret", "X-Api-Key" => "typ3d" }

    before do
      destination = create(:destination, endpoint:, url: "https://hook:pa55@api.example.com/in?token=t0k", headers: { "X-Destination-Team" => "d3st" })
      stub_request(:put, %r{api.example.com/in/hooks}).to_return(status: 202, body: "queued")
      perform_enqueued_jobs do
        send_edit(target: "destination", destination_id: destination.id, http_method: "PUT", query: "mode=test",
                  header_pairs: sent_pairs.map { |name, value| { name:, value: } })
      end
    end

    def show_event = get("/acme/production/endpoints/stripe/events/#{event.id}")
    def page = Nokogiri::HTML(response.body)
    def request_section = page.at_css(".wh-delivery__request")
    def request_line = request_section.at_css(".wh-delivery__request-line").text.squish
    def sent_headers = request_section.css(".wh-delivery__headers .wh-kv tr").to_h { |row| row.css("th, td").map(&:text) }
    def headers_toggle = request_section.at_css(".wh-delivery__headers").then { |details| [ details["open"], details.at_css("summary").text ] }

    it "shows the method, URL and body in Request, next to the attempts and response in Response" do
      show_event

      expect([ request_section.at_css(".wh-delivery__heading").text, request_line, request_section.css(".wh-code--body").map { |code| code.text.squish },
               page.at_css(".wh-delivery__response").text.squish ]).to match([ "Request", sent_line, [ '{ "type": "charge.succeeded", "amount": 0 }',
                                                                                                 '{"type":"charge.succeeded","amount":0}' ], include("Response", "HTTP 202", "queued") ])
    end

    it "shows the headers sent behind a collapsed disclosure, with secrets masked" do
      show_event

      expect([ headers_toggle, sent_headers, response.body ]).to match(
        [ [ nil, "Headers (10)" ], include("Content-Type" => "application/json", "X-Shop" => "acme", "Stripe-Signature" => "•••", "Authorization" => "•••",
                                           "X-Api-Key" => "•••", "X-Destination-Team" => "•••", "Idempotency-Key" => Delivery.sole.id), not_match(/s1gn|s3cret|typ3d|d3st|pa55|t0k/) ]
      )
    end

    it "still shows what was sent after the destination is edited" do
      endpoint.destinations.sole.update!(url: "https://new.example.com/other", header_pairs: [ { "name" => "X-New", "value" => "n3w" } ])
      show_event

      expect([ request_line, sent_headers.keys ]).to match([ sent_line, include("X-Destination-Team").and(exclude("X-New")) ])
    end
  end

  describe "wrapping the sent body" do
    def wrapped_views = Nokogiri::HTML(response.body).css(".wh-delivery__request .wh-code--body").to_h { |code| [ code["data-whq-body-view-target"], code.classes.include?("wh-code--wrap") ] }

    def send_and_show(**attributes)
      stub_request(:post, "https://api.example.com/in/hooks").to_return(status: 200)
      destination = create(:destination, endpoint:, url: "https://api.example.com/in")
      perform_enqueued_jobs { send_edit(target: "destination", destination_id: destination.id, **attributes) }
      get "/acme/production/endpoints/stripe/events/#{event.id}"
    end

    it "keeps pretty JSON indented and wraps only the raw view" do
      send_and_show

      expect(wrapped_views).to eq("pretty" => false, "raw" => true)
    end

    it "wraps both views of a body that isn't JSON" do
      send_and_show(body: "type=charge.succeeded&amount=0", header_pairs: [ { name: "Content-Type", value: "application/x-www-form-urlencoded" } ])

      expect(wrapped_views).to eq("pretty" => true, "raw" => true)
    end

    it "wraps both views of a body sent as JSON that doesn't parse" do
      send_and_show(body: "type=charge.succeeded&amount=0")

      expect(wrapped_views).to eq("pretty" => true, "raw" => true)
    end
  end

  it "replays to a destination the event already went to" do
    destination = create(:destination, endpoint:)
    stub_request(:any, /api.example.com/).to_return(status: 200)
    Delivery.create!(received_at: event.received_at, event_id: event.id, destination:, endpoint_id: endpoint.id, organization_id: organization.id, state: "succeeded")
    perform_enqueued_jobs { send_edit(target: "destination", destination_id: destination.id) }

    expect(Delivery.where(event_id: event.id).pluck(:state)).to eq(%w[succeeded succeeded])
  end

  it "sends to the editor's tunnel" do
    tunnel = organization.tunnels.create!(endpoint:, user:, access_token: create(:access_token, organization:, user:), name: "mbp", target: "http://localhost:3000")

    expect { send_edit(target: "tunnel") }.to have_broadcasted_to(tunnel.stream).with(hash_including(event: hash_including(path: "hooks")))
  end

  it "refuses private addresses" do
    send_edit(target: "url", url: "http://169.254.169.254/latest/meta-data")

    expect([ response.status, response.body, Delivery.count ]).to match([ 422, include("send to public servers"), 0 ])
  end
end
