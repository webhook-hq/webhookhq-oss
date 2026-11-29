# Deleting your own account (AccountDeletion). The page shows what happens to each organization
# first; deleting needs the email typed out, plus the password and a two-factor code where set.
class AccountDeletionsController < ApplicationController
  before_action { @deletion = AccountDeletion.new(current_user) }

  def new; end

  def create
    unless params[:confirmation].to_s.strip.casecmp?(current_user.email) &&
           current_user.confirm_identity(password: params[:current_password], code: params[:code])
      flash.now[:alert] = "Your account wasn't deleted: the email, password or code didn't match."
      return render :new, status: :unprocessable_content
    end

    if @deletion.call
      sign_out(current_user)
      redirect_to new_user_session_url, notice: "Your account was deleted. We've emailed you a confirmation.", status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end
end
