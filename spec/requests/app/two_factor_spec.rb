require "rails_helper"

RSpec.describe "Two-factor authentication" do
  let(:password) { "correct horse battery staple" }
  let(:recovery_codes) { [] }
  let(:user) { create(:user, :two_factor, email: "priya@example.com", recovery_codes:) }

  before { host! app_host }

  def sign_in_with_password(password_attempt = password)
    post "/sign-in", params: { user: { email: user.email, password: password_attempt } }
  end

  def submit_code(code) = post("/sign-in/two-factor", params: { two_factor: { code: } })

  describe "signing in" do
    it "asks for a code after the password" do
      sign_in_with_password

      expect(response).to redirect_to("http://#{app_host}/sign-in/two-factor")
    end

    it "isn't signed in before the code" do
      sign_in_with_password
      get "/"

      expect(response).to redirect_to("http://#{app_host}/sign-in")
    end

    it "signs in with the code" do
      sign_in_with_password
      submit_code(current_totp(user))
      get "/"

      expect(response).to have_http_status(:ok) # signed in, so the dashboard shows instead of the sign-in redirect
    end

    it "signs in with a recovery code" do
      sign_in_with_password
      submit_code(recovery_codes.first)

      expect(response).to redirect_to("http://#{app_host}/")
    end

    it "doesn't ask for a code after a wrong password" do
      sign_in_with_password("wrong password!")

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects a wrong code" do
      sign_in_with_password
      submit_code("000000")

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "locks the account after too many wrong codes" do
      sign_in_with_password
      User.maximum_attempts.times { submit_code("000000") }

      expect(user.reload).to be_access_locked
    end

    it "expires the code step after 5 minutes" do
      sign_in_with_password
      travel 6.minutes
      submit_code(current_totp(user))

      expect(response).to redirect_to("http://#{app_host}/sign-in")
    end

    it "asks for a code after signing in with Google too" do
      user.identities.create!(provider: "google", uid: "123")
      mock_social_auth(uid: "123", email: user.email)
      get "/auth/google/callback"

      expect(response).to redirect_to("http://#{app_host}/sign-in/two-factor")
    end
  end

  describe "account settings" do
    let(:new_user) { create(:user) }

    before { sign_in new_user }

    it "shows a QR code to set up" do
      get "/account/two-factor/new"

      expect(response.body).to include("<svg", "QR code for your authenticator app")
    end

    it "turns on with a code and the password, showing the recovery codes" do
      get "/account/two-factor/new"
      post "/account/two-factor", params: { code: current_totp(new_user), current_password: password }

      expect(response.body).to include("Save your recovery codes")
    end

    it "needs the password to turn on" do
      get "/account/two-factor/new"
      post "/account/two-factor", params: { code: current_totp(new_user), current_password: "wrong" }

      expect(new_user.reload).not_to be_two_factor_enabled
    end

    it "turns off with a code and the password" do
      sign_in user
      delete "/account/two-factor", params: { code: current_totp(user), current_password: password }

      expect(user.reload).not_to be_two_factor_enabled
    end

    it "stays on without a valid code" do
      sign_in user
      delete "/account/two-factor", params: { code: "000000", current_password: password }

      expect(user.reload).to be_two_factor_enabled
    end
  end
end
