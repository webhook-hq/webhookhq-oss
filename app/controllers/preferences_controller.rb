# The signed-in user's display preferences (account settings): their time zone, or none to use
# each organization's.
class PreferencesController < ApplicationController
  def update
    if current_user.update(params.expect(user: [ :time_zone ]))
      redirect_to edit_user_registration_url, notice: "Preferences saved.", status: :see_other
    else
      redirect_to edit_user_registration_url, alert: current_user.errors.full_messages.to_sentence, status: :see_other
    end
  end
end
