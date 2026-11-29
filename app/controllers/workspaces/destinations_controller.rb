# Where an endpoint forwards its webhooks. Added and listed on the endpoint's settings page, where URLs and header values are masked; the edit page
# shows them in full, so the browser doesn't keep it.
module Workspaces
  class DestinationsController < ApplicationController
    include WorkspaceScoped
    before_action { @endpoint = current_workspace.endpoints.find_by!(slug: params[:endpoint_slug]) }
    before_action(except: :create) { @destination = @endpoint.destinations.find(params[:id]) }

    def create
      destination = @endpoint.destinations.build(destination_params.merge(organization: current_organization, created_by: current_user))
      if destination.save
        audit(destination_id: destination.id)
        redirect_to settings_url, notice: "New webhooks to #{@endpoint.name} are now forwarded to #{destination.label}.", status: :see_other
      else
        redirect_to settings_url, alert: destination.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def edit
      no_store
    end

    def update
      if @destination.update(destination_params)
        redirect_to settings_url, notice: "#{@destination.label} saved. New deliveries use these settings.", status: :see_other
      else
        no_store
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @destination.destroy!
      redirect_to settings_url, notice: "Stopped forwarding to #{@destination.label}.", status: :see_other
    end

    def resume
      @destination.resume!
      redirect_to settings_url, notice: "Forwarding to #{@destination.label} again, starting with the webhooks that waited.", status: :see_other
    end

    private

    # header_pairs comes as rows of name and value; the form always sends at least one row, so
    # removing every header sends an empty one.
    def destination_params = params.expect(destination: [ :url, :name, { header_pairs: [ %i[name value] ] } ])

    def settings_url
      edit_organization_workspace_endpoint_url(organization_slug: current_organization, workspace_slug: current_workspace,
                                               slug: @endpoint, anchor: "destinations")
    end
  end
end
