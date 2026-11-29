# The signature debugger's settings for an endpoint: the provider and its signing secret
# (encrypted). Every member. Leaving the secret empty keeps the saved one.
module Workspaces
  class EndpointSignaturesController < ApplicationController
    include WorkspaceScoped
    before_action { @endpoint = current_workspace.endpoints.find_by!(slug: params[:endpoint_slug]) }

    def update
      attributes = params.expect(endpoint: %i[signature_scheme signing_secret])
      @endpoint.signature_scheme = attributes[:signature_scheme].presence
      @endpoint.signing_secret = attributes[:signing_secret] if attributes[:signing_secret].present?
      if @endpoint.save
        redirect_to edit_url, notice: "Signatures are checked on every event's page.", status: :see_other
      else
        redirect_to edit_url, alert: @endpoint.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def destroy
      @endpoint.update!(signature_scheme: nil, signing_secret: nil)
      redirect_to edit_url, notice: "Signing secret removed.", status: :see_other
    end

    private

    def edit_url
      edit_organization_workspace_endpoint_url(organization_slug: current_organization, workspace_slug: current_workspace,
                                               slug: @endpoint, anchor: "signatures")
    end
  end
end
