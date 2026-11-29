require "active_support/core_ext/integer/time"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # The app's one secret, from the WHQ_APP_SECRETS JSON secret ({"secret_key_base": "..."}).
  # Active Record encryption keys are derived from it, so it must never change. Asset
  # precompilation runs without it (SECRET_KEY_BASE_DUMMY, Rails' own name).
  if (secret_key_base = WhqEnv.secret("APP_SECRETS")["secret_key_base"].presence)
    config.secret_key_base = secret_key_base
  end

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Turn on fragment caching in view templates.
  config.action_controller.perform_caching = true

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # Store uploaded files on the local file system (see config/storage.yml for options).
  config.active_storage.service = :local

  # Assume all access to the app is happening through a TLS-terminating reverse proxy, and force
  # it over https (Strict-Transport-Security, secure cookies). WHQ_SSL=false serves plain http
  # instead, for trying it out on localhost (config.x.https in config/application.rb).
  config.assume_ssl = config.x.https
  config.force_ssl = config.x.https

  # Skip http-to-https redirect for the default health check endpoint.
  config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Log to STDOUT in Rails' text format, each line starting with the process (WhqLog::Formatter),
  # then the request id and, behind Cloudflare, its CF-Ray (config.log_tags in config/application.rb).
  config.logger = ActiveSupport::TaggedLogging.new(ActiveSupport::Logger.new(STDOUT).tap { |logger| logger.formatter = WhqLog::Formatter.new })

  # Change to "debug" to log everything (including potentially personally-identifiable information!).
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Shared cache in Valkey (Redis-compatible), used across the app's processes.
  config.cache_store = :redis_cache_store, { url: WhqEnv.redis_url("redis://localhost:6379/0") }

  # Replace the default in-process and non-durable queuing backend for Active Job.
  config.active_job.queue_adapter = :solid_queue

  # Email goes out through an SMTP server when WHQ_SMTP is set (a JSON secret: address, port,
  # user_name, password, and optionally authentication, domain, enable_starttls, tls). Without
  # it, no email is sent (docs/SELF-HOSTING.md, Email).
  # Delivery errors raise, so EmailDeliveryJob can retry. Mailer link host: config/initializers/hosts.rb.
  smtp = WhqEnv.secret("SMTP").symbolize_keys
  if smtp.any?
    config.action_mailer.delivery_method = :smtp
    config.action_mailer.smtp_settings = { open_timeout: 5, read_timeout: 10 }
      .merge(smtp.slice(:address, :port, :user_name, :password, :authentication, :domain, :enable_starttls, :enable_starttls_auto, :tls))
  else
    config.action_mailer.perform_deliveries = false
  end

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [ :id ]

  # Only answer requests for our own hosts (DNS rebinding protection), except the health check.
  config.hosts = [ "", "www.", "app.", "in.", "mcp." ].map { |prefix| "#{prefix}#{config.x.domain}" }
  config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
end
