# Opening and closing CLI tunnels (Tunnel): `whq listen` POSTs here, then connects to
# Action Cable (TunnelChannel) with the same token.
module Api
  module V1
    class TunnelsController < BaseController
      def create
        slug = params.require(:endpoint)
        endpoint = accessible_endpoints.find_by(slug:)
        unless endpoint
          return render_error(:not_found, "not_found", "No endpoint #{slug.to_s.first(100)} in #{Current.organization.slug}, or this token can't see it. " \
                                                       "Use the last part of the endpoint's URL.")
        end
        tunnel = Current.organization.tunnels.build(endpoint:, access_token: @access_token, user: Current.user,
                                                    name: params[:name].presence || "CLI", target: params.require(:target))
        return render_invalid(tunnel) unless tunnel.save

        render json: { tunnel: { id: tunnel.id, endpoint: EventJson.endpoint(endpoint), heartbeat_seconds: Tunnel::HEARTBEAT.to_i,
                                 cable_url:, cable_origin: Rails.configuration.x.app_url } }, status: :created
      end

      def destroy
        Current.organization.tunnels.find_by!(id: params[:id], access_token: @access_token).disconnect!
        head :no_content
      end

      private

      def cable_url
        "#{request.ssl? ? "wss" : "ws"}://#{request.host_with_port}#{ActionCable.server.config.mount_path || "/cable"}"
      end
    end
  end
end
