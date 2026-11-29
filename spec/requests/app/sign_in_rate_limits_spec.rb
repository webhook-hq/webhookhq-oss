require "rails_helper"

RSpec.describe "Rate limits on the sign-in forms", :perform_jobs do
  around do |example|
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    Rails.cache = original
  end

  let(:password) { "correct horse battery staple" }
  let(:user) { create(:user, email: "priya@example.com") }

  before { host! app_host }

  def from(ip) = { "REMOTE_ADDR" => ip }
  def sign_in_form(email: user.email, password: self.password, ip: "203.0.113.1") = post("/sign-in", params: { user: { email:, password: } }, env: from(ip))
  def ask_for_reset(email, ip: "203.0.113.1") = post("/password", params: { user: { email: } }, env: from(ip))
  def emails_to(address) = ActionMailer::Base.deliveries.count { it.to.include?(address) }

  # The page without what changes on every request (CSRF tokens, CSP nonces) or names the email.
  def page_without(email) = response.body.gsub(email, "EMAIL").gsub(/(nonce|content|value)="[^"]*"/, '\\1=""')

  describe "signing in" do
    it "shows the form again with an alert after 20 tries from one IP address" do
      21.times { sign_in_form(password: "wrong password!!") }

      expect([ response.status, response.body ]).to match([ 429, include("Too many tries. Wait up to 10 minutes") ])
    end

    it "doesn't check the password over the limit, even a right one" do
      20.times { sign_in_form(email: "someone@example.com") }
      sign_in_form

      expect([ response.status, get("/account/edit") ]).to eq([ 429, 302 ]) # not signed in
    end

    it "doesn't start the two-factor step over the limit" do
      two_factor_user = create(:user, :two_factor)
      20.times { sign_in_form(email: "someone@example.com") }
      sign_in_form(email: two_factor_user.email)

      expect(response).to have_http_status(:too_many_requests)
    end

    it "counts each IP address on its own" do
      20.times { sign_in_form(email: "someone@example.com") }
      sign_in_form(ip: "203.0.113.2")

      expect(response).to redirect_to("http://#{app_host}/")
    end

    it "logs a warning without the email" do
      20.times { sign_in_form(email: "someone@example.com") }
      lines = capture_log(levels: true) { sign_in_form }

      expect(lines.grep(/rate limited/).sole).to include("WARN", "form=users/sessions").and(exclude(user.email))
    end
  end

  describe "emails" do
    it "sends at most 5 reset emails an hour to one address, from any IP address" do
      6.times { |i| ask_for_reset(user.email, ip: "203.0.113.#{i + 1}") }

      expect([ response.status, emails_to(user.email) ]).to eq([ 429, 5 ])
    end

    it "counts the address however it's typed" do
      5.times { ask_for_reset(user.email, ip: "203.0.113.9") }
      ask_for_reset(" PRIYA@Example.com ", ip: "203.0.113.10")

      expect(response).to have_http_status(:too_many_requests)
    end

    it "takes at most 5 email requests an hour from one IP address" do
      6.times { |i| ask_for_reset("person#{i}@example.com") }

      expect(response).to have_http_status(:too_many_requests)
    end

    it "answers the same whether or not an account has the address" do
      pages = [ user.email, "nobody@example.com" ].map do |email|
        6.times { |i| ask_for_reset(email, ip: "198.51.100.#{i + 1}") }
        page_without(email)
      end

      expect(pages.uniq.size).to eq(1)
    end

    it "limits asking for the confirmation email again" do
      user.update_columns(confirmed_at: nil) # rubocop:disable Rails/SkipsModelValidations
      6.times { post "/confirmation", params: { user: { email: user.email } } }

      expect([ response.status, response.body ]).to match([ 429, include("Too many tries. Wait up to 1 hour") ])
    end

    it "limits asking for the unlock email again" do
      user.lock_access!(send_instructions: false)
      6.times { post "/unlock", params: { user: { email: user.email } } }

      expect([ response.status, emails_to(user.email) ]).to eq([ 429, 5 ])
    end

    it "limits signing up" do
      6.times { |i| post "/account", params: { user: { name: "Sam", email: "sam#{i}@example.com", password:, terms_of_service: "1" } } }

      expect([ response.status, User.where("email LIKE 'sam%'").count ]).to eq([ 429, 5 ])
    end
  end

  describe "the two-factor step" do
    let(:user) { create(:user, :two_factor) }

    it "shows the code form again with an alert after 20 codes from one IP address" do
      post "/sign-in", params: { user: { email: user.email, password: } }
      4.times { 5.times { post "/sign-in/two-factor", params: { two_factor: { code: "000000" } } } && user.unlock_access! }
      post "/sign-in/two-factor", params: { two_factor: { code: current_totp(user) } }

      expect([ response.status, response.body ]).to match([ 429, include("Enter your code", "Too many tries") ])
    end
  end
end
