module TwoFactorHelpers
  def current_totp(user) = ROTP::TOTP.new(user.reload.otp_secret).now
end

RSpec.configure do |config|
  config.include TwoFactorHelpers
end
