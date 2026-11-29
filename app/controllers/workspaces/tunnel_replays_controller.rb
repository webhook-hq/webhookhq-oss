# Sends an event again to the viewer's own open CLI tunnel on its endpoint (replay into
# localhost from the dashboard). Every member.
module Workspaces
  class TunnelReplaysController < ApplicationController
    include WorkspaceScoped

    def create
      endpoint = current_workspace.endpoints.find_by!(slug: params[:endpoint_slug])
      event = endpoint.events.find(params[:event_id])
      audit(event: event.short_id)
      tunnel = Tunnel.open.find_by(endpoint:, user: current_user)
      notice = tunnel ? (TunnelDelivery.send_event(tunnel, event) && "Sent to #{tunnel.label}.") : nil
      redirect_to organization_workspace_endpoint_event_url(organization_slug: current_organization, workspace_slug: current_workspace,
                                                            endpoint_slug: endpoint, id: event.id),
                  status: :see_other, **(notice ? { notice: } : { alert: "No tunnel of yours is listening on #{endpoint.name}. Run whq listen first." })
    end
  end
end
