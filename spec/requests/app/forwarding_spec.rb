require "rails_helper"

RSpec.describe "Forwarding" do
  let(:organization) { create(:organization, slug: "acme") }
  let(:workspace) { create(:workspace, organization:, slug: "production") }
  let!(:endpoint) { create(:endpoint, workspace:, name: "Stripe") }
  let(:user) { create(:user) }

  def endpoint_path = "/acme/production/endpoints/#{endpoint.slug}"
  def destinations_path = "#{endpoint_path}/destinations"

  before do
    host! app_host
    sign_in user
  end

  context "with the owner" do
    before { create(:membership, organization:, user:, role: "owner") }

    it "adds a destination" do
      post destinations_path, params: { destination: { url: "https://api.example.com/hooks", name: "Orders API" } }

      expect([ endpoint.destinations.sole.label, flash[:notice] ]).to match([ "Orders API", include("now forwarded to Orders API") ])
    end

    it "explains why a URL can't be used" do
      post destinations_path, params: { destination: { url: "http://localhost:3000/hooks" } }

      expect([ endpoint.destinations.count, flash[:alert] ]).to match([ 0, "URL is a local address: forwarding only reaches public servers. To test against your own machine, use the CLI." ])
    end

    it "shows destinations without their secrets" do
      create(:destination, endpoint:, url: "https://bot:hunter2@api.example.com/hooks?token=abc123")
      get "#{endpoint_path}/edit"

      expect([ response.body.include?("hunter2"), response.body.include?("abc123"), response.body ])
        .to match([ false, false, include("api.example.com") ])
    end

    it "adds a destination with headers, and lists only their names" do
      post destinations_path, params: { destination: { url: "https://api.example.com/hooks", header_pairs: [ { name: "X-Api-Key", value: "k3y-value" } ] } }
      get "#{endpoint_path}/edit"

      expect([ endpoint.destinations.sole.headers, response.body.include?("k3y-value"), response.body ])
        .to match([ { "X-Api-Key" => "k3y-value" }, false, include("<code>X-Api-Key</code>") ])
    end

    it "edits a destination on a page the browser doesn't keep" do
      destination = create(:destination, endpoint:, headers: { "X-Api-Key" => "old", "X-Old" => "1" })
      get "#{destinations_path}/#{destination.id}/edit"
      cache_control = response.headers["Cache-Control"]
      patch "#{destinations_path}/#{destination.id}", params: { destination: { url: destination.url, header_pairs: [ { name: "X-Api-Key", value: "new" } ] } }

      expect([ cache_control, destination.reload.headers ]).to eq([ "no-store", { "X-Api-Key" => "new" } ])
    end

    it "removes every header when only an empty row is sent" do
      destination = create(:destination, endpoint:, headers: { "X-Api-Key" => "old" })
      patch "#{destinations_path}/#{destination.id}", params: { destination: { url: destination.url, header_pairs: [ { name: "", value: "" } ] } }

      expect(destination.reload.headers).to eq({})
    end

    it "shows what's wrong with an edit" do
      destination = create(:destination, endpoint:)
      patch "#{destinations_path}/#{destination.id}", params: { destination: { url: destination.url, header_pairs: [ { name: "Host", value: "evil" } ] } }

      expect([ response.status, response.body ]).to match([ 422, include("can&#39;t set Host") ])
    end

    it "resumes a paused destination" do
      destination = create(:destination, endpoint:, paused_at: 1.hour.ago)
      post "#{destinations_path}/#{destination.id}/resume"

      expect(destination.reload).not_to be_paused
    end

    it "emails the endpoint's managers that a paused destination resumed", :perform_jobs do
      destination = create(:destination, endpoint:, name: "Orders API", paused_at: 1.hour.ago)
      post "#{destinations_path}/#{destination.id}/resume"

      expect(ActionMailer::Base.deliveries.map { |mail| [ mail.to, mail.subject ] }).to eq([ [ [ user.email ], "Deliveries to Orders API have resumed" ] ])
    end

    it "removes a destination" do
      destination = create(:destination, endpoint:)

      expect { delete "#{destinations_path}/#{destination.id}" }.to change(Destination, :count).by(-1)
    end

    describe "an event whose delivery failed" do
      let(:event) { create(:event, endpoint:, processed_at: nil) }

      def delivery = Delivery.sole

      before do
        create(:destination, endpoint:, name: "Orders API")
        event && EventProcessor.process_batch
        Delivery.update_all(state: "failed", attempts_count: 1, # rubocop:disable Rails/SkipsModelValidations
                            attempts: [ { at: Time.current.iso8601, number: 1, status: 500, duration_ms: 12, body: "boom" } ])
        DeliveryQueue.delete_all
      end

      it "shows the delivery with its attempts and the response" do
        get "#{endpoint_path}/events/#{event.id}"

        expect(response.body).to include("Orders API", "Gave up after 1 attempt: HTTP 500", "boom", "wh-delivery-dot--failed")
      end

      it "sends it again, once" do
        post "#{endpoint_path}/events/#{event.id}/deliveries/#{delivery.id}/retry"

        expect([ DeliveryQueue.sole.retries_left, delivery.state ]).to eq([ 0, "pending" ])
      end
    end
  end

  it "can't reach another organization's destinations" do
    create(:membership, organization: create(:organization), user:, role: "owner")
    destination = create(:destination, endpoint:)
    delete "#{destinations_path}/#{destination.id}"

    expect([ response.status, Destination.exists?(destination.id) ]).to eq([ 404, true ])
  end
end
