# WebhookHQ serves the domain and four subdomains of config.x.domain (WHQ_DOMAIN; subdomain
# constraints), shown here for the development domain, webhookhq.test:
#   root     webhookhq.test      the bare domain: redirects to the app's sign-in (sets no cookies)
#   www      www.webhookhq.test  redirects to the bare domain
#   app      app.webhookhq.test  dashboard, sign-in, settings, API (the session cookie)
#   ingest   in.webhookhq.test   webhook endpoint URLs that people give to providers
#   mcp      mcp.webhookhq.test  the MCP server for coding agents (/v1/mcp): access tokens, no cookies
domain = Rails.configuration.x.domain

# Full host names, for places without a request: mailer links, background jobs, the CLI.
Rails.configuration.x.hosts = ActiveSupport::OrderedOptions.new.merge!(
  root: domain,
  www: "www.#{domain}",
  app: "app.#{domain}",
  ingest: "in.#{domain}",
  mcp: "mcp.#{domain}"
)

# Rails splits hosts into subdomain and domain assuming a two-part domain (webhookhq.test).
# Derive the split from the configured domain instead, so "localhost" (one part) and longer
# domains route correctly: with "localhost", app.localhost is the app, not the bare domain.
tld_length = domain.count(".")
Rails.application.config.action_dispatch.tld_length = tld_length
ActionDispatch::Http::URL.tld_length = tld_length

# In development, accept the configured domain and its subdomains (production lists exact hosts).
Rails.application.config.hosts << ".#{domain}" if Rails.env.development?

# Links in emails (confirmation, password reset, invitations) always point at the app, over https
# when config.x.https (config/application.rb).
mailer_url_options = { host: Rails.configuration.x.hosts.app, protocol: Rails.configuration.x.https ? "https" : "http" }
# The port people reach the app on, when it isn't the protocol's own: WHQ_PUBLIC_PORT (such as
# 8080 for docker compose on localhost), else 3000 in development. Not taken from PORT: foreman
# gives every other process (jobs, events, deliveries) a different one, and behind a proxy the
# app's own port isn't the one people use.
public_port = WhqEnv.fetch("PUBLIC_PORT") { "3000" if Rails.env.development? }
mailer_url_options[:port] = Integer(public_port, 10) if public_port.present?
# The app's base URL, e.g. for sign-in callback URLs registered with GitHub, Google and Microsoft.
Rails.configuration.x.app_url = URI::Generic.build(scheme: mailer_url_options[:protocol], host: mailer_url_options[:host],
                                                   port: mailer_url_options[:port]).to_s
# Live updates connect from app pages only.
Rails.application.config.action_cable.allowed_request_origins = [ Rails.configuration.x.app_url ]

# Base of endpoint URLs shown in the app: https://in.<domain>/<organization>/<endpoint>.
Rails.configuration.x.ingest_url = URI::Generic.build(scheme: mailer_url_options[:protocol], host: Rails.configuration.x.hosts.ingest,
                                                      port: mailer_url_options[:port]).to_s
# The MCP server's URL, as people add it to Claude Code or Cursor: https://mcp.<domain>/v1/mcp.
Rails.configuration.x.mcp_url = URI::Generic.build(scheme: mailer_url_options[:protocol], host: Rails.configuration.x.hosts.mcp,
                                                   port: mailer_url_options[:port], path: "/v1/mcp").to_s
ActiveSupport.on_load(:action_mailer) { self.default_url_options = mailer_url_options }

# Where people write for help; emails mention it (they're sent from a no-reply address).
Rails.configuration.x.support_email = WhqEnv.fetch("SUPPORT_EMAIL") { "support@#{domain}" }
