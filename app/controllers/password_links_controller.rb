# Emails the signed-in user a link to set a password (Devise's reset password email). For users
# who signed up with GitHub, Google or Microsoft and have no password yet.
class PasswordLinksController < ApplicationController
  def create
    current_user.send_reset_password_instructions
    redirect_to edit_user_registration_url, status: :see_other,
                notice: "We sent a link to #{current_user.email}. Open it to set your password."
  end
end
