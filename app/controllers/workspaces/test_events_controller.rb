# Signed test events: a sample Stripe, GitHub or Shopify webhook,
# signed with the endpoint's secret (or one given here), sent to a destination, a URL or the
# member's own tunnel. It's also stored as an event of the endpoint, marked as a test, so what
# was sent and the answer show up like any other webhook.
module Workspaces
  class TestEventsController < ApplicationController
    include WorkspaceScoped
    before_action :set_endpoint

    def new
      provider = params[:provider].presence_in(TestEvents::PROVIDERS.keys) || @endpoint.signature_scheme.presence_in(TestEvents::PROVIDERS.keys) || "stripe"
      type = params[:event_type].presence_in(TestEvents.types(provider)) || TestEvents.types(provider).first
      @form = TestEventForm.new(provider:, event_type: type, body: TestEvents.body(provider, type), destination_id: @endpoint.destinations.first&.id,
                                target: @tunnel ? "tunnel" : (@endpoint.destinations.any? ? "destination" : "url"))
    end

    def create
      @form = TestEventForm.new(params.expect(test_event: %i[provider event_type secret body target destination_id url]))
      @form.secret = saved_secret if @form.secret.blank?
      return render(:new, status: :unprocessable_content) unless @form.valid?

      request = TestEvents.build(@form.provider, @form.event_type, secret: @form.secret, body: @form.body.to_s)
      @edit = EditedRequest.new(http_method: "POST", path: "", query: "", headers: request[:headers], body: request[:body],
                                target: @form.target, destination_id: @form.destination_id, url: @form.url)
      destination = @endpoint.destinations.find_by(id: @form.destination_id) if @form.target == "destination"
      @edit.errors.add(:destination_id, "is needed: pick one") if @form.target == "destination" && !destination
      @edit.errors.add(:target, "is your tunnel, but none is listening: run whq listen") if @form.target == "tunnel" && !@tunnel
      if !@edit.valid? || @edit.errors.any?
        @edit.errors.each { |error| @form.errors.add(error.attribute, error.message) }
        return render(:new, status: :unprocessable_content)
      end

      event = record(request)
      audit(sample: "#{@form.provider_name} #{@form.event_type}")
      Replay.send!(event:, edit: @edit, destination:, tunnel: @tunnel)
      redirect_to organization_workspace_endpoint_event_url(organization_slug: current_organization, workspace_slug: current_workspace,
                                                            endpoint_slug: @endpoint, id: event.id),
                  notice: "Signed #{@form.provider_name} #{@form.event_type} sent. Your server's answer appears in Deliveries.", status: :see_other
    end

    private

    def set_endpoint
      @endpoint = current_workspace.endpoints.find_by!(slug: params[:endpoint_slug])
      @tunnel = Tunnel.open.find_by(endpoint: @endpoint, user: current_user)
    end

    def saved_secret = (@endpoint.signing_secret if @endpoint.signature_scheme == @form.provider)

    # Stored like a received webhook (header names as ingest writes them) and marked as a test
    # with a header forwarding never sends on.
    def record(request)
      headers = request[:headers].transform_keys { |name| name.split("-").map(&:capitalize).join("-") }.merge("X-Webhookhq-Test" => "Signed test event")
      body = request[:body]
      json = EventSummary.parse(body)
      now = Time.current
      Event.create!(id: SecureRandom.uuid, endpoint: @endpoint, organization: current_organization, workspace_id: @endpoint.workspace_id,
                    http_method: "POST", path: "", query_string: "", headers:, content_type: "application/json", body:, body_size: body.bytesize,
                    received_at: now, processed_at: now, json_body: EventSummary.jsonb_compatible?(json, body), **EventSummary.for(headers, body, json:))
    end

    def new_url
      new_organization_workspace_endpoint_test_event_url(organization_slug: current_organization, workspace_slug: current_workspace, endpoint_slug: @endpoint)
    end
  end
end
