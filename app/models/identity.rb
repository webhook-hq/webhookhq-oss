# A GitHub, Google or Microsoft account connected to a user, for signing in. Only the provider's
# stable user id is kept (and the email it reported, to show in account settings); no access
# tokens are stored. One account per provider per user.
class Identity < ApplicationRecord
  PROVIDERS = {
    "github" => "GitHub",
    "google" => "Google",
    "microsoft" => "Microsoft"
  }.freeze

  belongs_to :user

  validates :provider, inclusion: { in: PROVIDERS.keys }, uniqueness: { scope: :user_id }
  validates :uid, presence: true, uniqueness: { scope: :provider }

  # Public: Lists the providers with credentials configured (config/initializers/omniauth.rb).
  # Only these get buttons.
  #
  # Returns the configured provider keys (Rails.configuration.x.oauth_providers).
  def self.enabled_providers = Rails.configuration.x.oauth_providers

  def self.provider_name(provider) = PROVIDERS.fetch(provider.to_s)

  def provider_name = self.class.provider_name(provider)
end
