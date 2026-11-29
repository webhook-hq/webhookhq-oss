# Two-factor authentication with an authenticator app (TOTP, RFC 6238) and one-time recovery
# codes. The TOTP secret is encrypted; recovery codes are stored only as SHA-256 digests and
# work once each. An accepted TOTP code can't be used again (otp_consumed_timestep).
#
# Setup: prepare_two_factor! creates a secret, the user scans provisioning_uri and confirms
# with a code (enable_two_factor!). Until then the secret is pending and sign-in is unchanged.
module TwoFactorAuthenticatable
  extend ActiveSupport::Concern

  ISSUER = "WebhookHQ".freeze
  RECOVERY_CODE_COUNT = 10

  included do
    encrypts :otp_secret
  end

  def two_factor_enabled? = otp_enabled_at.present?

  def prepare_two_factor!
    update!(otp_secret: ROTP::Base32.random) if otp_secret.blank? || two_factor_enabled?
  end

  def provisioning_uri = totp.provisioning_uri(email)

  # Public: Turns two-factor on when the code matches the pending secret.
  #
  # code - The String code from the authenticator app (spaces are ignored).
  #
  # Examples
  #
  #   user.enable_two_factor!("123 456")
  #   # => ["k3x9p-7mq2d", ...]
  #
  # Returns the Array of recovery code Strings to show once, or nil when two-factor is already
  # on, there's no pending secret or the code doesn't match.
  # Raises ActiveRecord::RecordInvalid if the user can't be saved.
  def enable_two_factor!(code)
    return if two_factor_enabled? || otp_secret.blank? || !verify_totp(code)

    codes = new_recovery_codes
    update!(otp_enabled_at: Time.current, otp_recovery_code_digests: codes.map { |c| recovery_code_digest(c) })
    codes
  end

  def disable_two_factor!
    update!(otp_secret: nil, otp_enabled_at: nil, otp_consumed_timestep: nil, otp_recovery_code_digests: [])
  end

  # Public: Checks a second factor at sign-in: a code from the authenticator app, or an unused
  # recovery code (which is then used up).
  #
  # code - The String the user typed.
  #
  # Returns true if two-factor is on and the code is accepted, else false.
  def verify_second_factor(code)
    two_factor_enabled? && (verify_totp(code) || consume_recovery_code(code))
  end

  def regenerate_recovery_codes!
    codes = new_recovery_codes
    update!(otp_recovery_code_digests: codes.map { |c| recovery_code_digest(c) })
    codes
  end

  def recovery_codes_left = otp_recovery_code_digests.size

  private

  def totp = ROTP::TOTP.new(otp_secret, issuer: ISSUER)

  # Accepts the current code and the ones either side, for clock drift.
  def verify_totp(code)
    code = code.to_s.gsub(/\s/, "")
    return false unless code.match?(/\A\d{6}\z/)

    timestep = totp.verify(code, drift_behind: 30, drift_ahead: 30, after: otp_consumed_timestep)
    return false unless timestep

    update_column(:otp_consumed_timestep, timestep) # rubocop:disable Rails/SkipsModelValidations
    true
  end

  def consume_recovery_code(code)
    digest = recovery_code_digest(code)
    return false unless otp_recovery_code_digests.include?(digest)

    update_column(:otp_recovery_code_digests, otp_recovery_code_digests - [ digest ]) # rubocop:disable Rails/SkipsModelValidations
    true
  end

  # Ten codes like "k3x9p-7mq2d" (50 random bits each).
  def new_recovery_codes
    Array.new(RECOVERY_CODE_COUNT) { SecureRandom.base58(10).downcase.insert(5, "-") }
  end

  def recovery_code_digest(code) = Digest::SHA256.hexdigest(code.to_s.downcase.gsub(/[^a-z0-9]/, ""))
end
