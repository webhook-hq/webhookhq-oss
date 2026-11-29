# One event of an endpoint: the endpoint page with that event selected. Clicking an event in the
# list loads only the detail pane (Turbo Frame "event"), so the list keeps its scroll position.
module Workspaces
  class EventsController < EndpointsController
    skip_before_action :set_endpoint
    before_action { @endpoint = current_workspace.endpoints.find_by!(slug: params[:endpoint_slug]) }

    def show
      load_events
      @event = @endpoint.events.find(params[:id])
      render "workspaces/endpoints/show"
    end
  end
end
