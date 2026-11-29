module Organizations
  class SettingsController < ApplicationController
    include OrganizationScoped
    before_action :require_manager, only: :update
    before_action :require_owner, only: %i[delete destroy]

    def show
      @organization = current_organization
    end

    def update
      @organization = current_organization
      @organization.assign_attributes(organization_params)
      audit(changes: @organization.changed.map { |attribute| Organization.human_attribute_name(attribute).downcase }.to_sentence.presence || "none")
      if @organization.save
        redirect_to organization_settings_url(organization_slug: @organization), notice: "Organization settings saved."
      else
        render :show, status: :unprocessable_content
      end
    end

    # Public: Shows the confirmation page: what deleting removes, then the checks.
    #
    # Returns nothing.
    def delete
      @organization = current_organization
    end

    # Public: Deletes the organization with its workspaces and everything in them, after the owner
    # types its URL name and confirms who they are. Other members are emailed.
    #
    # Returns nothing; redirects to the app, or renders the confirmation page again when the name,
    # password or code doesn't match.
    def destroy
      organization = @organization = current_organization
      unless params[:confirmation].to_s.strip == organization.slug && current_user.confirm_identity(password: params[:current_password], code: params[:code])
        flash.now[:alert] = "The organization wasn't deleted: the name, password or code didn't match."
        return render :delete, status: :unprocessable_content
      end

      notify = organization.memberships.includes(:user).where.not(user: current_user).map { |m| [ m.user.email, m.user.name ] }
      organization.destroy!
      notify.each do |email, name|
        AccountMailer.with(email:, name:, organization: organization.name, deleted_by: current_user.name).organization_deleted.deliver_later
      end
      redirect_to app_root_url, notice: "#{organization.name} was deleted.", status: :see_other
    end

    private

    def require_owner
      return if current_membership.owner?

      redirect_to organization_settings_url(organization_slug: current_organization), alert: "Only owners can delete the organization.", status: :see_other
    end

    # The slug only while it isn't locked by endpoints (Organization#slug_locked?).
    def organization_params
      params.expect(organization: current_organization.slug_locked? ? %i[name time_zone] : %i[name slug time_zone])
    end
  end
end
