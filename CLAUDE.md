# CLAUDE.md

WebhookHQ captures, debugs and delivers webhooks. This repository is the self-hosted edition (FSL-1.1-ALv2, `LICENSE.md`): one Rails app you run on your own domain (`docs/SELF-HOSTING.md`). It is webhooks only: no API client, no MQTT, no general-purpose tunnel.

## Where the rules live

This file holds what applies everywhere. Each area has its own `CLAUDE.md` next to its code, which Claude Code loads when you work in that folder. Read the area's file before changing something there, even when you start from another folder.

- `app/views/CLAUDE.md`: building app pages: ERB versus Ant Design, forms, layout and UI patterns.
- `app/javascript/CLAUDE.md`: React components through turbo-mount, Stimulus, theme, styles, light and dark.
- `app/models/CLAUDE.md`: the domain: organizations, members, workspaces, retention, bins, endpoints, events, signatures, test events, replay, tunnels.
- `app/controllers/CLAUDE.md`: app structure: organization scoping, settings, access tokens and the API, members, account.
- `app/controllers/ingest/CLAUDE.md`: the ingest path (one cached lookup, one insert, never 5xx).
- `app/models/forwarding/CLAUDE.md`: delivering webhooks to destinations.
- `app/mailers/CLAUDE.md`: emails.
- `db/CLAUDE.md`: migrations, partitions, the audit database.

## Skills

How to do each kind of change (`.claude/skills/`); the rules stay in the `CLAUDE.md` files. Start with `whq-feature`, which says which of the others apply.

- `whq-feature`: the whole loop, from issue to a change ready for review.
- `whq-route`: controllers and routes on the app host and API v1: scoping, roles, audit messages, errors and paging, request specs.
- `whq-ui`: app pages: structure, forms and Ant Design fields, patterns, styles, copy.
- `whq-component`: React components (Ant Design via turbo-mount), Stimulus controllers, new form field types.
- `whq-data`: models and migrations: new migrations only, `structure.sql`, secrets, versions, tenant scoping.
- `whq-tests`: which spec to write, the spec style and helpers, system specs, proving specs fail without the change.
- `whq-ingest`: the ingest path: one lookup and one insert, never 5xx, URL compatibility, the benchmark.
- `whq-forwarding`: delivery to destinations, retries, replay: outbound safety and specs.

## Keeping knowledge in the repo

- Project knowledge lives in the repo, never only in one person's or one agent's memory: rules in these `CLAUDE.md` files, checks in `bin/conventions` and the specs, how to run it in `docs/SELF-HOSTING.md`. Personal preferences go in `CLAUDE.local.md` (git-ignored).
- When work turns up a rule that isn't written down (a review correction, a gotcha), the same change records it: as a check in `lib/conventions.rb` when a pattern can catch it, otherwise in the area's `CLAUDE.md`. When code goes, its rules go with it.
- Why the architecture is the way it is: `docs/decisions/`. Read the relevant record before proposing to change something it covers; a new architectural choice gets a record in the same change.
- Contributions follow `CONTRIBUTING.md` (setup, specs, conventions, the pull request title, the license of contributions); vulnerabilities are reported as `SECURITY.md` says, never in a public issue.

## Engineering principles

- Prefer an established gem over our own code when one fits (paper_trail, action-audit, Devise, OmniAuth), and adapt around it with configuration or a thin wrapper. Build custom only when no gem fits, and say why: less code to maintain beats a perfect fit.
- Check UI changes in a browser before calling them done (desktop and a 360px phone, light and dark): `script/browser_check`, then look at every screenshot. Specs don't catch layout problems.
- Documentation comments on classes, modules and public methods follow [TomDoc](http://tomdoc.org): a description (starting with a verb for methods), then `Examples`, `Arguments` (with types and defaults) and `Returns`/`Raises` where they apply. Private helpers get a comment only when the why isn't obvious. Keep the comment density as it is: document what the name doesn't say, never the obvious. `bin/conventions` (`tomdoc-returns`) fails a documented public method without a `Returns` or `Raises` line; A pull request that only changes comments proves it with `script/comments_only main`.
- Settings that differ between installations are environment variables (below), with a default that works on localhost and a line in `.env.example`; never a value that only fits one installation (a domain, a region, an account).

## Stack

- Rails 8.1 with Turbo and Stimulus. Pages are server-rendered by Rails; interactive pieces (tables, forms, switchers, modals) are React components using Ant Design, mounted into those pages with turbo-mount (`app/javascript/CLAUDE.md`). Don't build a separate single-page app.
- Vite (vite_rails) bundles JavaScript and CSS; Node comes from mise like Ruby. Ant Design gets the CSP nonce from the page so its runtime styles are allowed.
- Settings and secrets come from environment variables; there are no Rails credentials. Every variable the app defines starts with `WHQ_` and is read through `WhqEnv` (`config/whq_env.rb`): `WhqEnv.fetch("DOMAIN")` for plain settings, `WhqEnv.secret("APP_DATABASE")` for secrets, which are always JSON objects (the way most secret managers store them): `WHQ_APP_DATABASE`/`WHQ_AUDIT_DATABASE` as `{"host", "port", "username", "password", "dbname"}`, `WHQ_<PROVIDER>_OAUTH` as `{"client_id", "client_secret"}`, `WHQ_SMTP` as Action Mailer's SMTP settings, `WHQ_APP_SECRETS` as `{"secret_key_base"}`. Variables other tools read under fixed names keep them (`RAILS_ENV`, `PORT`, `RAILS_MAX_THREADS`, `RAILS_LOG_LEVEL`, `WEB_CONCURRENCY`, `SOLID_QUEUE_IN_PUMA`, `TZ`, `SECRET_KEY_BASE_DUMMY`). The secret key base is the only app secret: Active Record encryption keys are derived from it (`config/initializers/active_record_encryption.rb`), so changing it makes encrypted data unreadable. In development and test the dotenv gem loads `.env` when Rails boots (git-ignored; `.env.example` lists every variable, so add new ones there); production gets them from its environment (with docker compose, from `.env` and `compose.yaml`).
- Ruby 4.0.9 through mise (`mise.toml`). Run commands as `bin/...` or `bundle exec ...` inside the project so mise's Ruby is used.
- PostgreSQL 17. Solid Queue tables live in the primary database so saving an event and queuing its jobs happen in one transaction. Don't move the queue to a separate database.
- Valkey (Redis-compatible) for Action Cable, `Rails.cache` and rate limits. Solid Cache and Solid Cable were removed on purpose: they added database writes to every webhook.
- Auth: Devise (email/password, confirmation required, 12-character minimum, lockout after 10 failures, 12-hour idle timeout, paranoid mode; settings in `config/initializers/devise.rb`). Sign-in with GitHub (OAuth 2.0), Google and Microsoft (generic OpenID Connect) via OmniAuth, each shown only when its credentials are set: providers in `config/initializers/omniauth.rb`, credentials from `WHQ_<PROVIDER>_OAUTH` (JSON), sign-in/linking rules in `SocialSignIn`, connected accounts in `identities`. Accounts link, and are created, only by a provider-verified email (an unverified one never makes an account; linking to an unconfirmed user drops its password and connected accounts); users without a password set one through an emailed link. Two-factor authentication (`TwoFactorAuthenticatable`): TOTP secret encrypted, recovery codes stored as SHA-256 digests; after the first factor, `start_two_factor_sign_in` sends users to `/sign-in/two-factor`, where wrong codes count towards the lockout; a password reset doesn't skip it or lift a lockout for those users (`Users::PasswordsController`). The sign-in forms and the code step are rate limited (`SignInRateLimits`: per IP, and per email address for forms that send email), answering with the form and an alert. The CLI authenticates with dashboard-generated access tokens, not a login.
- Running it: the `Dockerfile` builds one image that runs as four processes, web (Thruster in front of Puma), jobs (Solid Queue), events (`bin/events`) and deliveries (`bin/deliveries`), the same as `Procfile.dev`. `compose.yaml` runs them with Postgres, Valkey and Mailpit; behind your own reverse proxy or CDN, it terminates TLS (`WHQ_SSL`) and its public ranges go in `WHQ_TRUSTED_PROXIES`. It needs nothing beyond Postgres, Valkey and, for email, an SMTP server (`WHQ_SMTP`; without it no email is sent). When Postgres can't take a webhook, ingest keeps it in a local spool (`tmp/ingest-spool`, the `ingest-spool` volume) until it can.

## Hosts

- One Rails app serves `config.x.domain` (`WHQ_DOMAIN`, your domain; default `localhost`, `webhookhq.test` in development and specs) and its subdomains, routed with subdomain constraints in `config/routes.rb`. With `localhost`, browsers and curl resolve `app.localhost` and the rest on their own.
  - The bare domain: no pages of its own; its root redirects to the app's sign-in, and `/new` to a new instant bin. `www.` redirects here (its root straight to sign-in).
  - `app.<domain>`: the product (sign-in, dashboard, settings, API). The session cookie is host-only (no domain attribute).
  - `mcp.<domain>/v1/mcp`: the MCP server for coding agents (`Mcp::V1::ServerController`, `ActionController::API`, no cookies; decision 0021). JSON-RPC over POST on the official `mcp` gem, MCP 2026-07-28 stateless requests plus 2025 clients on the same URL, authenticated with access tokens through the API's own code (`AccessTokenAuthentication`). People put this URL in their clients' settings, so the path keeps its version: a redesign is `/v2/mcp` beside it, never a change to v1's tools that breaks them.
  - `in.<domain>/<organization>/<endpoint>[/any/path]`: webhook ingest, `ActionController::API`, any HTTP method. Instant bins use `/b/<slug>` (`b` is a reserved organization slug, owned by the `Bin` system organization). People configure these URLs in providers, so never change the host or path format, and never let an old URL stop working or reach another organization.
- Route scopes set the subdomain in their defaults, so `*_url` helpers point at the right host from anywhere. Use `_url` (not `_path`) for links that cross hosts. Outside a request (mailers, jobs), use `Rails.configuration.x.hosts.app` etc. Links use https when `config.x.https` (`WHQ_SSL`) and carry `WHQ_PUBLIC_PORT` when people reach the app on another port (`config/initializers/hosts.rb`).
- Request specs default to the bare domain; switch with `host! app_host` / `ingest_host` / `mcp_host` (`spec/support/hosts.rb`).

## Tenancy

- `users >-< organizations` through `memberships`, with one role per organization: owner, admin or member. Organizations hold the members and workspaces, with no limits on either; workspaces belong to organizations; endpoints and everything below belong to a workspace, never to a user (users are only `created_by`). Details in `app/models/CLAUDE.md`.
- Every member opens every workspace of the organization and works in it; owners and admins also manage the organization's settings, members, invitations, workspaces and service tokens; owners also manage other owners and delete the organization.
- URLs carry the organization and workspace: `/:organization_slug/:workspace_slug/...`. Slugs can't use reserved route names.
- Organization pages load the organization only through the signed-in user's memberships (`OrganizationScoped`) and workspaces only through that organization (`WorkspaceScoped`); anything else is a 404. Query through `current_organization`, never `Organization.find`.

## Audit

- Two parts: audit lines for every action (action-audit gem) and versions of what changed (paper_trail). Ingest and framework routes are left out.
- Audit lines: `Auditable` (in `ApplicationController` and `Api::V1::BaseController`) logs one line tagged `AUDIT` per action, failures included (`config/initializers/action_audit.rb`: action, message, outcome, actor `user:`/`token:`, organization and workspace ids); failed sign-ins get one from a Warden hook. They follow the Logging rules below, in Rails' text format like every other line, not JSON: the message, then `key=value` ids, e.g. `[web] [<request id>] [AUDIT] Invited a member as admin action=invitations#create outcome=succeeded actor=user:<id> organization_id=<id> invitation_id=<id>`. **No personal data in them:** no email addresses, names, free-text labels (token or endpoint names a person typed) or URLs people entered. Refer to people and things by id (`member_id=`, `invitation_id=`, `token_id=`, `destination_id=`); the versions in the audit database hold the names. Slugs and roles aren't personal and may appear. Messages live in `config/audit.yml` by controller path and action; `spec/requests/audit_messages_spec.rb` fails when a route has none, so new routes need one. Messages interpolate only URL parameters, defaults from what the controller loaded (`@endpoint`, `@destination`, `@event`, `@membership`, `@invitation`, `Current.organization`/`workspace`) and values the action passes with `audit(key: value)`; never request bodies, secrets or payloads. A successful action whose message lacks a value raises in development and test; failures show `?`.
- Versions: organization records `include Versioned` and call `versioned` (paper_trail with `AuditVersion`, `ignore:` for columns that change on their own, `if:`/`unless:` to skip instant bins). Versions live in the separate **audit database** (`AuditRecord`, `config/database.yml` `audit:`, migrations in `db/audit_migrate`, dump `db/audit_structure.sql`; `WHQ_AUDIT_DATABASE` when on another server, else `WHQ_APP_DATABASE`'s), carry `organization_id`/`workspace_id` (no foreign keys across databases), whodunnit (`user:`/`token:` id, empty for the app's own jobs), IP and request id. They aren't in the primary's transactions, so a rolled-back save can leave a version. `AuditVersion::Serializer` masks secrets, digests and encrypted columns as it writes (`MASKED`) and keeps only the host of destination URLs; add new secret columns there. Versions are deleted after a year (`EventRetention`) and with their organization. There's no page for them: read them from the audit database.

## Data, privacy and security

- Never log webhook payloads, headers or signatures. `config/initializers/filter_parameter_logging.rb` filters them; keep it that way and don't log them manually.

## Logging

Logs must answer "what happened to this webhook, delivery, job or request, and why" with one search, not a chain of queries. They stay in Rails' usual text format (as in the console: `Started POST …`, `Completed 200 OK in 6ms`), not JSON. Production writes each process's output to standard output (`docker compose logs web`), for whatever collects your logs to search by text.
- **The request id is the correlation id:** a UUID we generate for every request (Rails' `request_id`), never one the caller sends. Rails would take an incoming `X-Request-Id`, so `config.action_dispatch.request_id_header` points at a header nobody sends; behind Cloudflare, its `CF-Ray` is logged beside it when present, to match Cloudflare's logs. A caller's own `X-Request-Id`, if they send one, is logged once per request as `client_request_id=` so they can quote it and you can find theirs; it's cleaned first (letters, digits, `-`, `_`, `.`, at most 128 characters, dropped if nothing is left) and never used as a tag or for correlation. It goes back in the `X-Request-Id` response header and on error pages and API errors, so people can quote it. Every ingest response also carries it as `X-WebhookHQ-Request-Id` (custom responses, handshakes and refusals included; a custom response can't change or remove it), documented in `docs/guides/ENDPOINTS.md`: providers show response headers in their delivery logs, so people find it there. It travels with the work the request starts: the jobs it enqueues (`request_id` in the job, restored as the log tag when the job runs), the event it stores, each delivery attempt and the spooled webhook when Postgres fails, so one search on it follows a webhook from ingest to its last delivery.
- **Tags on every line:** the process and the request id (`config.log_tags`), and the job id inside jobs, so the lines of one request or job can be pulled out together even when processes interleave. Work that no request started (scheduled jobs, the events and deliveries loops) gets a new UUID per run or batch, tagged the same way.
- **Our own lines are a short sentence then `key=value` pairs**, with the same keys everywhere so one text search finds every line about a thing: `Delivery failed event_id=8c1e… delivery_id=91b… status=503 attempt=2 retry_at=…`. Keys: `organization_id`, `workspace_id`, `endpoint_id`, `event_id`, `destination_id`, `delivery_id`, `job_id`, `user_id`/`token_id` (ids only), `outcome` (`ok`, `failed`, `retrying`, `held`, `skipped`), `duration_ms`, `status`, `attempt`.
- **Log at boundaries and decisions,** one line each, never inside tight loops: ingest accepted or refused (and why: unknown endpoint, failed endpoint auth, an instant bin's daily limit, sent to the fallback), each delivery attempt (status, duration, when the next retry is), job start and failure, every call to another service (SMTP, OAuth providers: outcome, duration, error class).
- **A failure says why and what happens next:** `error=` (the class) and a short message without data, then the consequence (`retry_at=`, gave up, waiting for a paused destination, fell back to the spool).
- **Levels mean something:** `info` for the normal path, `warn` for degraded but handled (fallback used, retrying, rate limited), `error` for what needs a person. Warnings and errors say their level on the line (`[deliveries] WARN [<id>] …`, `WhqLog::Formatter`); info lines look as they do in Rails. A job's lines are tagged `[jobs]` wherever it runs (also inside Puma, with `SOLID_QUEUE_IN_PUMA`).
- **Job arguments are never logged** (`config.active_job.log_arguments = false`): mail jobs carry email addresses, names and raw invitation and Devise tokens. Pass ids to jobs, and log ids from inside them.
- **Control characters are escaped** in a line's message and values (`WhqLog.line`), so nothing a caller sends can end a line early or forge another.
- **Never in a log line:** payloads, headers, signatures, secrets, tokens, passwords, email addresses or names. Ids only; the rule above and `filter_parameter_logging.rb` still apply.
- A change that adds a path (a job, an external call, a new outcome) adds its log line with these keys; a spec checks the line for anything on the ingest or delivery path.

## Time zones

- Everything is stored, processed and logged in UTC: `config.time_zone`, Active Record, `TZ=UTC` (mise in development, the Docker image in production) and the database.
- Pages show times in the viewer's zone: `User#time_zone`, else `Organization#time_zone` (default UTC; new organizations take the creator's browser zone), set per request in `ApplicationController#use_viewer_time_zone`. Zones are IANA names (`TimeZones`). Use `l(time, format: :with_zone)` where the exact time matters.

## Tests

- RSpec. Request specs for controllers, model specs for validations and scopes, job specs for delivery logic.
- System specs (`spec/system/`, Capybara with Cuprite in headless Chrome, `spec/support/system.rb`) for anything a person does in the browser: a change to interactive behaviour (Stimulus controllers, components, forms, live updates, toasts) comes with one. Sign in through the form (`sign_in`), fill Ant Design fields with `fill_in_field` and `choose_option`; JavaScript errors fail the spec.
- WebMock blocks real HTTP; stub destinations in forwarding specs.
- Cover the critical paths: ingest, storage, forwarding, retries, replay, signature verification, tenant isolation.
- Never create records in the test database outside specs (e.g. demo data for screenshots); use the development database instead. Preview data belongs to `claude-preview@example.com` (and its organizations), which `script/browser_check` signs in as, and is deleted afterwards.

## Commands

```sh
docker compose up -d postgres valkey  # Postgres + Valkey for development (bin/setup starts them)
bin/setup                # .env, gems, git hooks, databases, then bin/dev
bin/dev                  # web + vite + jobs + events + deliveries
bundle exec rspec        # tests
bin/rubocop              # lint
bin/conventions          # project conventions (lib/conventions.rb)
bin/ci                   # all checks CI runs
docker compose up -d     # the whole app in containers, as self-hosters run it (docs/SELF-HOSTING.md)
script/worktree_setup 2  # in a git worktree: own databases, ports and .env (slot 1-9)
script/worktree_teardown # in a git worktree: drop its databases before removing it
bin/dev --ssl            # the same over https (mkcert certificate in config/ssl; also bin/rails s --ssl)
script/browser_check /claude-preview/production  # screenshots + checks of app pages
script/benchmark/run     # ingest benchmark (production mode, throwaway database)
script/comments_only main                 # the branch changed nothing but comments (TomDoc conversions)
```

Parallel work happens in git worktrees, each set up with its own slot, so specs and servers never share databases or ports with the main checkout (`WHQ_DATABASE_SUFFIX`, `PORT`, `VITE_RUBY_PORT`, `WHQ_REDIS_URL`). Email links in development always point at port 3000.

`bin/conventions` checks the conventions in these files that a pattern can catch (inline styles, hard-coded colours, `ENV` outside `WhqEnv`, impure components, Stimulus prefixes, tenant scoping, `.env.example`, the decisions index, merged migrations left unchanged, TomDoc `Returns` lines). When such a convention changes, change its rule in `lib/conventions.rb` and `spec/lib/conventions_spec.rb`; a line that must break a rule says so with `conventions:allow <rule>`.

## Commit messages

Pull requests are squash-merged, so their title is the commit on `main`: one line, Conventional Commits, lowercase description, no trailing period, at most 72 characters. Example: `feat(ingest): store raw body before parsing`. CI checks it with `bin/check-commit-message`; commits inside a pull request can be anything.
