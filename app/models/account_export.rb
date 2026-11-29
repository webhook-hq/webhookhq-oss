# Everything WebhookHQ holds about a user as an account holder, as JSON (GDPR rights of access
# and portability). Secrets are never included: no password hash, TOTP secret, recovery codes
# or tokens. Webhook data is exported per workspace, not here.
class AccountExport
  def initialize(user)
    @user = user
  end

  def filename = "webhookhq-account-#{Date.current.iso8601}.json"

  def to_h
    {
      exported_at: Time.current.iso8601,
      account: account,
      sign_ins: sign_ins,
      organizations: @user.memberships.includes(:organization).map do |membership|
        { name: membership.organization.name, slug: membership.organization.slug, role: membership.role,
          joined_at: membership.created_at.iso8601 }
      end,
      connected_accounts: @user.identities.map { |i| { provider: i.provider_name, email: i.email, connected_at: i.created_at.iso8601 } },
      access_tokens: @user.access_tokens.includes(:organization).map do |token|
        { name: token.name, organization: token.organization.slug, created_at: token.created_at.iso8601,
          expires_at: token.expires_at&.iso8601, last_used_at: token.last_used_at&.iso8601 }
      end
    }
  end

  private

  def account
    {
      name: @user.name, email: @user.email, created_at: @user.created_at.iso8601,
      email_confirmed_at: @user.confirmed_at&.iso8601, password_set: @user.password?,
      two_factor_enabled_at: @user.otp_enabled_at&.iso8601
    }
  end

  def sign_ins
    {
      count: @user.sign_in_count,
      current: { at: @user.current_sign_in_at&.iso8601, ip: @user.current_sign_in_ip },
      previous: { at: @user.last_sign_in_at&.iso8601, ip: @user.last_sign_in_ip }
    }
  end
end
