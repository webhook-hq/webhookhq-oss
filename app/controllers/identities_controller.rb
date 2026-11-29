# Disconnects a GitHub, Google or Microsoft account from the signed-in user, unless it's their
# only way to sign in.
class IdentitiesController < ApplicationController
  def destroy
    identity = current_user.identities.find(params[:id])
    audit(provider: identity.provider_name)
    if current_user.last_sign_in_method?(identity)
      redirect_to edit_user_registration_url, status: :see_other,
                  alert: "Set a password or connect another account before disconnecting #{identity.provider_name}."
    else
      identity.destroy!
      redirect_to edit_user_registration_url, status: :see_other, notice: "#{identity.provider_name} account disconnected."
    end
  end
end
