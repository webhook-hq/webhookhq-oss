# Who a token belongs to. The CLI calls this to check a token (whq login).
module Api
  module V1
    class MeController < BaseController
      def show
        render json: {
          organization: { name: Current.organization.name, slug: Current.organization.slug },
          user: Current.user && { name: Current.user.name, email: Current.user.email },
          token: { name: @access_token.name, type: @access_token.service? ? "service" : "personal",
                   expires_at: @access_token.expires_at&.iso8601 }
        }
      end
    end
  end
end
