# Endpoints in a workspace. Every member can create and use them, with a chosen slug or a random
# one.
module Workspaces
  class EndpointsController < ApplicationController
    include WorkspaceScoped
    before_action :set_endpoint, only: %i[show edit update destroy]
    helper_method :endpoint_event_url

    def show
      load_events
      @event = @events.first && @endpoint.events.find(@events.first.id)
    end

    def new
      @endpoint = current_workspace.endpoints.build
    end

    def create
      @endpoint = current_workspace.endpoints.build(endpoint_params.merge(organization: current_organization, created_by: current_user))
      if @endpoint.save
        redirect_to endpoint_url(@endpoint), notice: "#{@endpoint.name} is ready. Point a webhook provider at its URL."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      if @endpoint.update(endpoint_params)
        redirect_to endpoint_url(@endpoint), notice: "Endpoint saved."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @endpoint.destroy!
      redirect_to organization_workspace_url(organization_slug: current_organization, workspace_slug: current_workspace),
                  notice: "#{@endpoint.name} was deleted. Its URL no longer accepts webhooks.", status: :see_other
    end

    private

    LIST_COLUMNS = %i[id received_at http_method path query_string content_type body_size event_type source].freeze
    PAGE_SIZE = 50

    # The newest events (without their bodies) matching the filters (EventQuery), or the page
    # before params[:before].
    def load_events
      @query = EventQuery.new(params.permit(*EventQuery::FILTERS))
      @filters = @query.filters
      scope = @query.apply(@endpoint.events.select(*LIST_COLUMNS))
      scope = scope.where(received_at: ...Time.zone.parse(params[:before])) if params[:before].present?
      @events = scope.limit(PAGE_SIZE + 1).to_a
      @older = @events.size > PAGE_SIZE
      @events = @events.first(PAGE_SIZE)
      @invalid_jsonpath = @query.invalid_jsonpath?
    end

    def set_endpoint
      @endpoint = current_workspace.endpoints.find_by!(slug: params[:slug])
    end

    # The slug only while the URL isn't locked by received events.
    def endpoint_params
      slug_editable = !@endpoint&.url_locked?
      permitted = slug_editable ? %i[name slug] : %i[name]
      params.expect(endpoint: permitted).tap { |p| p.delete(:slug) if p[:slug].blank? }
    end

    def endpoint_url(endpoint)
      organization_workspace_endpoint_url(organization_slug: current_organization, workspace_slug: current_workspace, slug: endpoint)
    end
    helper_method :endpoint_url

    def endpoint_event_url(endpoint, event)
      organization_workspace_endpoint_event_url(organization_slug: current_organization, workspace_slug: current_workspace,
                                                endpoint_slug: endpoint, id: event.id)
    end
  end
end
