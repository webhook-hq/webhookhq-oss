# Sends a failed delivery again, once, straight away.
module Workspaces
  class DeliveriesController < ApplicationController
    include WorkspaceScoped

    def retry
      endpoint = current_workspace.endpoints.find_by!(slug: params[:endpoint_slug])
      event = endpoint.events.find(params[:event_id])
      delivery = Delivery.for_event(event).find(params[:id])
      audit(event: event.short_id, delivery_id: delivery.id, destination_id: delivery.destination_id)

      notice = if delivery.destination&.paused?
        "#{delivery.destination.label} is paused. Resume it in the endpoint's settings to send this."
      elsif Forwarding::Retry.call(delivery)
        "Sending to #{delivery.destination.label} again."
      else
        "This delivery is already being sent."
      end
      redirect_to organization_workspace_endpoint_event_url(organization_slug: current_organization, workspace_slug: current_workspace,
                                                            endpoint_slug: endpoint, id: event.id), notice:, status: :see_other
    end
  end
end
