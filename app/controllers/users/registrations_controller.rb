# Sign-up: creates the user together with "<first name>'s organization" and its "Default"
# workspace, owned by the new user, in one transaction (unless they sign up from an invitation).
# When the operator set terms (Consent.terms_required?), the box is required, and the user's terms
# Consent is saved in the same transaction.
# Rate limited per IP address and email address (SignInRateLimits).
module Users
  class RegistrationsController < Devise::RegistrationsController
    include SignInRateLimits

    limit_tries(**EMAILS, per_email: true)
    before_action :configure_sign_up_params, only: :create
    before_action :configure_account_update_params, only: :update

    # Public: Sends Devise's own DELETE /account to the account deletion page. Devise's action
    # would delete without any checks; deletion goes through AccountDeletionsController instead.
    #
    # Returns nothing; redirects to the account deletion page.
    def destroy
      redirect_to new_account_deletion_url, status: :see_other
    end

    protected

    # Signing up from an invitation for the same email: the invitation link already proved the
    # address, so no confirmation email, and no personal organization (the user joins the
    # inviting one on the next page). Anyone else gets their own organization.
    def build_resource(hash = {})
      super
      invited = pending_invitation&.email
      case action_name
      when "new"
        resource.email = invited if invited && resource.email.blank?
      when "create"
        resource.terms_required = Consent.terms_required?
        resource.consents.build(Consent.sign_up_terms(request)) if resource.terms_required && resource.terms_of_service
        if invited && resource.email.casecmp?(invited)
          resource.skip_confirmation!
        else
          resource.build_personal_organization
        end
      end
    end

    def configure_sign_up_params
      devise_parameter_sanitizer.permit(:sign_up, keys: %i[name terms_of_service])
    end

    def configure_account_update_params
      devise_parameter_sanitizer.permit(:account_update, keys: [ :name ])
    end

    # Changing the email or password needs the current password; the name alone doesn't. Users who
    # only sign in with GitHub, Google or Microsoft have no password, so they can only change their
    # name here; they set a password through an emailed link (PasswordLinksController), which also
    # proves they still own the email.
    def update_resource(resource, params)
      sensitive = params[:password].present? || (params[:email].present? && !params[:email].casecmp?(resource.email))
      return super if resource.password? && sensitive

      resource.update_without_password(params.slice(:name))
    end

    def after_sign_up_path_for(user) = after_sign_in_path_for(user)

    def after_inactive_sign_up_path_for(_user) = new_user_session_url

    def after_update_path_for(_user) = edit_user_registration_url
  end
end
