source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.4"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use postgresql as the database for Active Record
gem "pg", "~> 1.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Bundle JavaScript and CSS with Vite [https://vite-ruby.netlify.app]
gem "vite_rails"
# Mount React (Ant Design) components inside Turbo pages [https://github.com/skryukov/turbo-mount]
gem "turbo-mount"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
# gem "bcrypt", "~> 3.1.7"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Accounts: sign-up, sign-in, confirmation, password reset, lockout [https://github.com/heartcombo/devise]
gem "devise", "~> 5.0"

# Sign in with Google, Microsoft and other OpenID Connect providers (configuration only), and with
# GitHub, which has no OpenID Connect sign-in, over OAuth 2.0 [https://github.com/omniauth/omniauth]
gem "omniauth", "~> 2.1"
gem "omniauth-rails_csrf_protection", "~> 2.0"
gem "omniauth-github", "~> 2.0"
gem "omniauth_openid_connect", "~> 0.8"

# Two-factor authentication: TOTP codes and the QR code for authenticator apps [https://github.com/mdp/rotp]
gem "rotp", "~> 6.3"

# Audit lines for controller actions, messages in config/audit.yml (Auditable).
gem "action-audit", "~> 1.0", require: "action_audit"
# Versions of what changed (Versioned, AuditVersion in the audit database).
gem "paper_trail", "~> 17.0"
gem "rqrcode", "~> 3.2"

# Background jobs in the primary Postgres database, so an event and its jobs commit together
gem "solid_queue"

# Valkey (Redis-compatible) for Action Cable pub/sub, Rails.cache and rate limits
gem "redis", "~> 6.1"

# Catch unsafe migrations before they lock tables in production
gem "strong_migrations"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

group :development, :test do
  # Loads .env (WHQ_ settings and JSON secrets, see .env.example) when Rails boots.
  gem "dotenv", "~> 3.2"

  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false
  gem "rubocop-rspec", require: false
  gem "rubocop-rspec_rails", require: false

  # Testing framework and test data
  gem "rspec-rails"
  gem "factory_bot_rails"
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"

  # Preview emails in the browser at /letter_opener instead of sending them
  gem "letter_opener_web", "~> 3.0"

  # Git hooks for commit message format and linting [https://github.com/evilmartians/lefthook]
  gem "lefthook", require: false
end

group :test do
  # Blocks real HTTP in tests and stubs destinations for forwarding specs
  gem "webmock"
  gem "simplecov", require: false

  # System specs: Capybara driving headless Chrome through Ferrum (spec/support/system.rb)
  gem "capybara"
  gem "cuprite"
end

# Inlines the email layout's CSS when sending, since many mail apps ignore <style>
gem "premailer-rails", "~> 1.12"

# Event exports as CSV (no longer a default gem in Ruby 4)
gem "csv", "~> 3.3"


# The MCP server (mcp.<domain>/v1/mcp): the official Ruby SDK, protocol 2026-07-28 (decision 0021)
gem "mcp", "~> 1.10"
