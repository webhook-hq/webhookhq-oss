# An endpoint's custom response (EndpointResponse): status, headers, body and delay. Resetting
# goes back to 200 with an empty body.
module Workspaces
  class EndpointResponsesController < ApplicationController
    include WorkspaceScoped
    before_action { @endpoint = current_workspace.endpoints.find_by!(slug: params[:endpoint_slug]) }

    def update
      attributes = params.expect(endpoint: [ :response_status, :response_body, :response_delay_ms, { response_header_pairs: [ %i[name value] ] } ])
      attributes[:response_status] = attributes[:response_status].presence
      attributes[:response_delay_ms] = attributes[:response_delay_ms].presence || 0
      if @endpoint.update(attributes)
        redirect_to edit_url, notice: "Response saved. Senders get it from their next webhook.", status: :see_other
      else
        redirect_to edit_url, alert: @endpoint.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def destroy
      @endpoint.reset_response
      @endpoint.save!
      redirect_to edit_url, notice: "Back to the default response: 200 with an empty body.", status: :see_other
    end

    private

    def edit_url
      edit_organization_workspace_endpoint_url(organization_slug: current_organization, workspace_slug: current_workspace,
                                               slug: @endpoint, anchor: "response")
    end
  end
end
