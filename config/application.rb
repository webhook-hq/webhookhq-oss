require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

# WHQ_ environment variables, with secrets as JSON (also used by config/database.yml).
require_relative "whq_env"
# WebhookHQ's own log lines (key=value) and the process tag.
require_relative "whq_log"

module Webhookhq
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks middleware])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # Everything is stored, processed and logged in UTC. Pages show times in the viewer's zone
    # (User#time_zone, else Organization#time_zone), set per request by ApplicationController.
    config.time_zone = "UTC"
    config.active_record.default_timezone = :utc
    # config.eager_load_paths << Rails.root.join("extras")

    # Don't generate system test files.
    config.generators.system_tests = nil

    # db/structure.sql instead of schema.rb: the events table is partitioned by day, which
    # schema.rb can't describe. Dumping needs pg_dump (Homebrew libpq, on the PATH via mise.toml).
    config.active_record.schema_format = :sql

    # Ingest stores raw bodies; don't parse them into params (lib/middleware/ingest_raw_body.rb).
    require_relative "../lib/middleware/ingest_raw_body"
    config.middleware.insert_before ActionDispatch::Static, IngestRawBody
    # The MCP server reads JSON-RPC bodies itself and keeps them out of the log (lib/middleware/mcp_raw_body.rb).
    require_relative "../lib/middleware/mcp_raw_body"
    config.middleware.insert_before ActionDispatch::Static, McpRawBody

    # The request id is ours, never the caller's (CLAUDE.md, Logging): RequestIds sets a new UUID
    # under a header nobody sends, which ActionDispatch::RequestId reads instead of X-Request-Id,
    # and returns it in X-Request-Id (lib/middleware/request_ids.rb).
    require_relative "../lib/middleware/request_ids"
    config.action_dispatch.request_id_header = RequestIds::INTERNAL_HEADER
    config.middleware.insert_before ActionDispatch::RequestId, RequestIds
    require_relative "../lib/middleware/error_pages"
    config.exceptions_app = ErrorPages.new(File.expand_path("../public", __dir__)) # error pages show the request id

    # Every request's lines carry its id, and Cloudflare's CF-Ray when it's there (behind
    # Cloudflare), to match Cloudflare's logs. The process tag comes first, from the production
    # logger's formatter (WhqLog::Formatter).
    config.log_tags = [ :request_id, ->(request) { RequestIds.cf_ray_tag(request.headers["CF-Ray"]) } ]
    # Active Job would log every job's arguments at info, unfiltered: mail jobs carry email
    # addresses, names and raw invitation and Devise tokens. Jobs log their class and id.
    config.active_job.log_arguments = false

    # Finished jobs are deleted instead of kept for a day: nothing reads them, and busy queues
    # would grow the table by millions of rows. Failed jobs stay in solid_queue_failed_executions.
    config.solid_queue.preserve_finished_jobs = false

    # WebhookHQ serves three hosts on this domain (see config/initializers/hosts.rb and config/routes.rb):
    # the app at app.<domain>, webhook ingest at in.<domain>, and the bare domain, which redirects to the app.
    config.x.domain = WhqEnv.fetch("DOMAIN", "localhost")
    # Whether people reach the app over https, which links, emails and secure cookies then use:
    # always in production unless WHQ_SSL is false (plain http on localhost, for trying it out),
    # and in development when started with --ssl (bin/dev, bin/rails), which sets WHQ_SSL=true.
    config.x.https = !Rails.env.test? && WhqEnv.fetch("SSL") { Rails.env.production? ? "true" : "false" } == "true"
    # What this installation calls itself in emails' footers.
    config.x.instance_name = WhqEnv.fetch("INSTANCE_NAME", "WebhookHQ")
    # How many days events and their deliveries are kept before EventRetention deletes them.
    config.x.retention_days = Integer(WhqEnv.fetch("RETENTION_DAYS", "30"), 10).tap do |days|
      raise ArgumentError, "WHQ_RETENTION_DAYS must be a whole number of days, at least 1" unless days.positive?
    end

    # Forwarding never connects to private or local addresses (Forwarding::Address), except in
    # development, where forwarding to an app on your own machine is the point.
    config.x.forwarding.allow_private_addresses = false

    # Nothing stores images, so there are no variants to make (and no image_processing gem to warn about).
    config.active_storage.variant_processor = :disabled

    # Text fields render as Ant Design inputs (see app/form_builders/application_form_builder.rb).
    config.action_view.default_form_builder = "ApplicationFormBuilder"

    # New tables use UUID primary keys (gen_random_uuid() is built into Postgres 13+).
    config.generators do |g|
      g.orm :active_record, primary_key_type: :uuid
    end
  end
end
