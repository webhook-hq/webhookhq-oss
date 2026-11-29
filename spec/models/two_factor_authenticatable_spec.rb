require "rails_helper"

RSpec.describe TwoFactorAuthenticatable do
  let(:user) { create(:user) }

  before { user.prepare_two_factor! }

  it "encrypts the secret" do
    expect(User.connection.select_value("SELECT otp_secret FROM users WHERE id = '#{user.id}'")).not_to include(user.otp_secret)
  end

  it "turns on with a valid code and returns ten recovery codes" do
    expect(user.enable_two_factor!(current_totp(user)).size).to eq(10)
  end

  it "stays off with a wrong code" do
    user.enable_two_factor!("000000")

    expect(user).not_to be_two_factor_enabled
  end

  describe "once on" do
    let!(:recovery_codes) { user.enable_two_factor!(current_totp(user)) }

    it "stores only digests of the recovery codes" do
      expect(user.otp_recovery_code_digests).not_to include(*recovery_codes)
    end

    it "doesn't accept the same code twice" do
      expect(user.verify_second_factor(ROTP::TOTP.new(user.otp_secret).now)).to be(false)
    end

    it "accepts the next code" do
      travel 30.seconds

      expect(user.verify_second_factor(current_totp(user))).to be(true)
    end

    it "accepts a recovery code once, ignoring case and dashes" do
      code = recovery_codes.first.upcase.delete("-")

      expect([ user.verify_second_factor(code), user.verify_second_factor(code) ]).to eq([ true, false ])
    end

    it "replaces the recovery codes" do
      old = recovery_codes.first
      user.regenerate_recovery_codes!

      expect(user.verify_second_factor(old)).to be(false)
    end

    it "clears everything when turned off" do
      user.disable_two_factor!

      expect(user.reload).to have_attributes(otp_secret: nil, two_factor_enabled?: false, otp_recovery_code_digests: [])
    end
  end
end
