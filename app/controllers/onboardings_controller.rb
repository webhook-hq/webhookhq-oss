# One-time setup after signing up (Onboarding): shown once, from the dashboard, until it's
# finished or skipped.
class OnboardingsController < ApplicationController
  include OrganizationScoped # for default_workspace_url
  skip_before_action :set_organization
  layout "auth"
  before_action :set_onboarding

  def show; end

  def update
    @onboarding.assign_attributes(params.expect(onboarding: %i[organization_name invite_emails time_zone]))
    if @onboarding.save
      redirect_to default_workspace_url(@organization), notice: done_message
    else
      render :show, status: :unprocessable_content
    end
  end

  def skip
    @onboarding.skip!
    redirect_to default_workspace_url(@organization), status: :see_other
  end

  private

  def set_onboarding
    @organization = current_user.memberships.owner.order(:created_at).first&.organization
    unless current_user.onboarding_pending? && @organization
      current_user.update!(onboarding_pending: false) if current_user.onboarding_pending?
      return redirect_to(app_root_url)
    end

    @onboarding = Onboarding.new(user: current_user, organization: @organization)
  end

  def done_message
    return "#{@organization.name} is ready." if @onboarding.emails.none?

    "#{@organization.name} is ready, and invitations are on their way to #{@onboarding.emails.to_sentence}."
  end
end
