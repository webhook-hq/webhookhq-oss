# Turns an endpoint's secret header on or off. A new secret is shown once, on a page the browser doesn't keep; only its digest is stored.
module Workspaces
  class EndpointAuthenticationsController < ApplicationController
    include WorkspaceScoped
    before_action { @endpoint = current_workspace.endpoints.find_by!(slug: params[:endpoint_slug]) }

    def update
      attributes = params.expect(endpoint: %i[auth_header_name auth_secret])
      @endpoint.auth_header_name = attributes[:auth_header_name].presence || "Authorization"
      attributes[:auth_secret].present? ? @endpoint.auth_secret = attributes[:auth_secret] : @endpoint.generate_auth_secret

      if @endpoint.save
        no_store
        render :show
      else
        redirect_to edit_url, alert: @endpoint.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def destroy
      @endpoint.remove_auth
      @endpoint.save!
      redirect_to edit_url, notice: "#{@endpoint.name} is open again: anyone with its URL can send to it.", status: :see_other
    end

    private

    def edit_url
      edit_organization_workspace_endpoint_url(organization_slug: current_organization, workspace_slug: current_workspace, slug: @endpoint)
    end
  end
end
