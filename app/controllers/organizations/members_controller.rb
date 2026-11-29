# Members of an organization and its pending invitations. Everyone can see the list; owners and
# admins change roles and remove people (admins can't touch owners); anyone can leave.
module Organizations
  class MembersController < ApplicationController
    include OrganizationScoped
    before_action :set_membership, only: %i[update destroy]

    def index
      @invitation = current_organization.invitations.build(role: "member")
    end

    def update
      role = params.expect(membership: [ :role ])[:role]
      unless @membership.manageable_by?(current_membership) && current_membership.assignable_roles.include?(role)
        return redirect_to members_url, alert: "You can't give #{@membership.user.name} that role."
      end

      audit(role:)
      if @membership.update(role:)
        redirect_to members_url, notice: "#{@membership.user.name} is now #{helpers.role_with_article(role)}.", status: :see_other
      else
        redirect_to members_url, alert: @membership.errors.full_messages.to_sentence, status: :see_other
      end
    end

    def destroy
      leaving = @membership == current_membership
      unless leaving || @membership.manageable_by?(current_membership)
        return redirect_to members_url, alert: "You can't remove #{@membership.user.name}.", status: :see_other
      end

      if @membership.destroy
        if leaving
          redirect_to app_root_url, notice: "You left #{current_organization.name}.", status: :see_other
        else
          redirect_to members_url, notice: "#{@membership.user.name} was removed from #{current_organization.name}.", status: :see_other
        end
      else
        redirect_to members_url, alert: @membership.errors.full_messages.to_sentence, status: :see_other
      end
    end

    private

    def set_membership
      @membership = current_organization.memberships.includes(:user).find(params[:id])
    end

    def members_url = organization_settings_members_url(organization_slug: current_organization)
  end
end
