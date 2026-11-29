# Access tokens for the CLI and API. Members manage their own personal tokens; owners and admins
# also see every token in the organization, can revoke any of them and create service tokens.
# A new token is shown once, in the response, and never stored in plain text.
module Organizations
  class AccessTokensController < ApplicationController
    include OrganizationScoped
    layout "application"

    def index
      @access_token = current_organization.access_tokens.build(expires_at: 90.days.from_now)
    end

    def create
      attributes = params.expect(access_token: %i[name expires_in_days kind])
      service = attributes.delete(:kind) == "service"
      if service && !current_membership.manager?
        return redirect_to tokens_url, alert: "Only owners and admins can create service tokens."
      end

      @access_token = current_organization.access_tokens.build(attributes.merge(user: service ? nil : current_user, created_by: current_user))
      audit(kind: service ? "a service" : "a personal")
      if @access_token.save
        audit(token_id: @access_token.id)
        no_store
        render :created
      else
        render :index, status: :unprocessable_content
      end
    end

    def destroy
      access_token = visible_tokens.find(params[:id])
      audit(token_id: access_token.id)
      access_token.destroy!
      redirect_to tokens_url, notice: "Token “#{access_token.name}” revoked. Anything using it stops working now.", status: :see_other
    end

    private

    def visible_tokens
      tokens = current_organization.access_tokens
      current_membership.manager? ? tokens : tokens.where(user: current_user)
    end
    helper_method :visible_tokens

    def tokens_url = organization_settings_access_tokens_url(organization_slug: current_organization)
  end
end
