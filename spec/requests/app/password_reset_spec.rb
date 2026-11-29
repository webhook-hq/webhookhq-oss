require "rails_helper"

RSpec.describe "Password reset" do
  let(:new_password) { "a brand new passphrase" }

  before { host! app_host }

  def reset_password(user)
    token = user.send_reset_password_instructions
    put "/password", params: { user: { reset_password_token: token, password: new_password, password_confirmation: new_password } }
  end

  def signed_in?
    get "/account/edit"
    response.ok?
  end

  describe "without two-factor authentication" do
    let(:user) { create(:user) }

    it "signs in after the reset" do
      reset_password(user)

      expect([ user.reload.valid_password?(new_password), signed_in? ]).to eq([ true, true ])
    end

    it "unlocks a locked account" do
      user.lock_access!(send_instructions: false)
      reset_password(user)

      expect(user.reload).not_to be_access_locked
    end
  end

  describe "with two-factor authentication" do
    let(:user) { create(:user, :two_factor) }

    it "asks for a code instead of signing in" do
      reset_password(user)

      expect([ response.location, signed_in? ]).to eq([ "http://#{app_host}/sign-in/two-factor", false ])
    end

    it "signs in with the code after the reset" do
      reset_password(user)
      post "/sign-in/two-factor", params: { two_factor: { code: current_totp(user) } }

      expect(signed_in?).to be(true)
    end

    it "keeps a lockout in place, so a reset gives no fresh tries at the code" do
      user.lock_access!(send_instructions: false)
      reset_password(user)
      follow_redirect!

      expect([ user.reload.access_locked?, response.body ]).to match([ true, include("your account is locked") ])
    end

    it "doesn't open the code step for a locked account" do
      user.lock_access!(send_instructions: false)
      reset_password(user)
      get "/sign-in/two-factor"

      expect(response).to redirect_to("http://#{app_host}/sign-in")
    end
  end
end
