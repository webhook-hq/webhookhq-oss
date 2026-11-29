# Sign-in providers. Google, Microsoft and any other OpenID Connect provider are configuration
# only: an issuer (with discovery) or its endpoints, plus a client id and secret. GitHub has no
# OpenID Connect sign-in that shares an email (its ID tokens carry only a subject), so it uses
# OAuth 2.0 with omniauth-github, which reads the verified primary email from GitHub's API.
#
# Credentials are secrets, one JSON object per provider: WHQ_GITHUB_OAUTH, WHQ_GOOGLE_OAUTH and
# WHQ_MICROSOFT_OAUTH, each {"client_id": "...", "client_secret": "..."} (config/whq_env.rb); in
# development, from .env (see .env.example). A provider without them stays registered but gets no
# button (Identity.enabled_providers).
#
# Callback URLs to register with each provider: https://app.webhookhq.test/auth/<provider>/callback
# (http://app.webhookhq.test:3000/auth/<provider>/callback in development, https:// when
# started with bin/dev --ssl, which Microsoft requires).
credential = ->(provider, key) { WhqEnv.secret("#{provider.upcase}_OAUTH")[key.to_s].presence }
callback_url = ->(provider) { "#{Rails.configuration.x.app_url}/auth/#{provider}/callback" }

openid_connect = lambda do |provider, issuer:, discovery: true, endpoints: {}|
  {
    name: provider, strategy_class: OmniAuth::Strategies::OpenIDConnect,
    issuer:, discovery:, scope: %i[openid email profile], response_type: :code, pkce: true, prompt: :select_account,
    client_options: {
      identifier: credential.(provider, :client_id), secret: credential.(provider, :client_secret),
      redirect_uri: callback_url.(provider), **endpoints
    }
  }
end

providers = {
  github: [ credential.(:github, :client_id), credential.(:github, :client_secret), { scope: "user:email" } ],

  google: [ openid_connect.(:google, issuer: "https://accounts.google.com") ],

  # The "common" endpoint takes personal Microsoft accounts and any work or school tenant. Its
  # discovery document publishes the issuer as a template, so the endpoints are listed here and
  # the issuer is checked against each token's tenant (OpenIDConnectTenantIssuer below).
  microsoft: [ openid_connect.(:microsoft, issuer: "https://login.microsoftonline.com/{tenantid}/v2.0", discovery: false, endpoints: {
    scheme: "https", host: "login.microsoftonline.com", port: 443,
    authorization_endpoint: "/common/oauth2/v2.0/authorize",
    token_endpoint: "/common/oauth2/v2.0/token",
    userinfo_endpoint: "https://graph.microsoft.com/oidc/userinfo",
    jwks_uri: "/common/discovery/v2.0/keys"
  }) ]
}

Devise.setup do |config|
  providers.each { |provider, args| config.omniauth(provider, *args) }
end

Rails.configuration.x.oauth_providers = providers.keys.map(&:to_s).select do |provider|
  credential.(provider, :client_id) && credential.(provider, :client_secret)
end

# Multi-tenant providers (Microsoft's "common" endpoint) publish an issuer template such as
# https://login.microsoftonline.com/{tenantid}/v2.0; each ID token's issuer names its own tenant.
# Fill the template in from the token's tid claim before the usual checks, as Microsoft
# documents. The signature, audience, expiry and nonce are verified as for any provider.
module OpenIDConnectTenantIssuer
  def verify_id_token!(id_token)
    template = options.issuer.to_s
    return super unless id_token && template.include?("{tenantid}")

    tenant = JSON::JWT.decode(id_token, :skip_verification)["tid"].to_s
    raise ::OpenIDConnect::ResponseObject::IdToken::InvalidIssuer, "Invalid ID token: no tenant" unless tenant.match?(/\A[0-9a-f-]{36}\z/)

    options.issuer = template.sub("{tenantid}", tenant)
    super
  ensure
    options.issuer = template if template
  end
end
OmniAuth::Strategies::OpenIDConnect.prepend(OpenIDConnectTenantIssuer)

# Sign-in starts with a POST carrying the CSRF token (omniauth-rails_csrf_protection), never a
# GET link, so other sites can't start it.
OmniAuth.config.allowed_request_methods = %i[post]
OmniAuth.config.logger = Rails.logger
