# Edit and replay: change a captured webhook (EditedRequest) and send it to a destination, a
# public URL or the member's own open tunnel. Every member. The result shows up in the event's
# deliveries.
module Workspaces
  class EventReplaysController < ApplicationController
    include WorkspaceScoped
    before_action :set_event

    def new
      @edit = EditedRequest.from(@event)
      @edit.target = @tunnel ? "tunnel" : (@endpoint.destinations.any? ? "destination" : "url")
    end

    def create
      @edit = EditedRequest.new(edit_params.merge(binary_body: EditedRequest.from(@event).binary_body))
      destination = @endpoint.destinations.find_by(id: @edit.destination_id) if @edit.target == "destination"
      @edit.errors.add(:destination_id, "is needed: pick one") if @edit.target == "destination" && !destination
      @edit.errors.add(:target, "is your tunnel, but none is listening: run whq listen") if @edit.target == "tunnel" && !@tunnel
      return render(:new, status: :unprocessable_content) if @edit.errors.any? || !@edit.valid?

      Replay.send!(event: @event, edit: @edit, destination:, tunnel: @tunnel)
      audit(sent_to: destination ? "a destination" : (@edit.target == "tunnel" ? "a CLI tunnel" : "a URL"), destination_id: destination&.id)
      redirect_to event_url, notice: "Sending your edited request. The result appears in Deliveries below.", status: :see_other
    end

    private

    def set_event
      @endpoint = current_workspace.endpoints.find_by!(slug: params[:endpoint_slug])
      @event = @endpoint.events.find(params[:event_id])
      @tunnel = Tunnel.open.find_by(endpoint: @endpoint, user: current_user)
    end

    def edit_params
      params.expect(edited_request: [ :http_method, :path, :query, :body, :target, :destination_id, :url, { header_pairs: [ %i[name value] ] } ])
    end

    def event_url
      organization_workspace_endpoint_event_url(organization_slug: current_organization, workspace_slug: current_workspace,
                                                endpoint_slug: @endpoint, id: @event.id)
    end
  end
end
