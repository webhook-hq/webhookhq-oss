# Endpoints the token can see, by slug: GET/POST /api/v1/endpoints, GET/PATCH/DELETE
# /api/v1/endpoints/:slug.
module Api
  module V1
    class EndpointsController < BaseController
      before_action :set_endpoint, only: %i[show update destroy]

      def index
        endpoints = accessible_endpoints.includes(:workspace, :organization).order(:created_at)
        endpoints = endpoints.where(workspace: accessible_workspaces.where(slug: params[:workspace])) if params[:workspace].present?
        render json: { endpoints: endpoints.map { |endpoint| EventJson.endpoint(endpoint) } }
      end

      def show = render(json: { endpoint: EventJson.endpoint(@endpoint) })

      def create
        workspace = accessible_workspaces.find_by!(slug: params.require(:workspace))

        endpoint = workspace.endpoints.build(endpoint_params(nil).merge(organization: Current.organization, created_by: Current.user))
        Current.workspace = workspace
        @endpoint = endpoint # audited by its slug and id (Auditable)
        endpoint.save ? render(json: { endpoint: EventJson.endpoint(endpoint) }, status: :created) : render_invalid(endpoint)
      end

      def update
        @endpoint.update(endpoint_params(@endpoint)) ? show : render_invalid(@endpoint)
      end

      def destroy
        @endpoint.destroy!
        head :no_content
      end

      private

      def set_endpoint
        @endpoint = accessible_endpoints.find_by!(slug: params[:id])
        Current.workspace = @endpoint.workspace
      end

      # The slug as on the endpoint form: only until webhooks have arrived.
      def endpoint_params(endpoint)
        slug_editable = !endpoint&.url_locked?
        keys = slug_editable ? %i[name slug] : %i[name]
        params.slice(*keys).permit(*keys)
      end
    end
  end
end
