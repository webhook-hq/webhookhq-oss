# WebhookHQ

Capture, debug and deliver webhooks. Nothing else.

WebhookHQ gives you a URL for any webhook provider, shows every request the moment it lands, forwards it to your servers or your laptop, and explains what went wrong when delivery fails. This is its self-hosted edition, source available under the Functional Source License: run it yourself, on your own domain, with every feature on and no limits.

<!-- Screenshot: the live event list of an endpoint, with one event open (docs/screenshot.png). -->

## Quick start

You need Docker with Compose.

```sh
git clone https://github.com/webhook-hq/webhookhq-oss.git && cd webhookhq-oss
cat > .env <<EOF
WHQ_APP_SECRETS='{"secret_key_base": "$(openssl rand -hex 64)"}'
WHQ_SMTP='{"address": "mailpit", "port": 1025}'
EOF
docker compose build web    # one image for web, jobs, events and deliveries
docker compose up -d
```

When `docker compose ps` shows web as healthy, sign up at http://app.localhost:8080/sign-up, confirm your email from Mailpit at http://localhost:8025, and send a webhook to the endpoint you create:

```sh
curl -X POST http://in.localhost:8080/<organization>/<endpoint> -H "Content-Type: application/json" -d '{"hello": "world"}'
```

[Self-hosting](docs/SELF-HOSTING.md) covers your own domain and TLS, email, backups, upgrades and retention.

## Features

- **Capture:** endpoint URLs with custom slugs and optional secret-header authentication; instant bins without an account.
- **Debug:** a live event list, the full request (body as JSON, XML or raw, headers, query, form), search by id, type, path, body or JSONPath, copy as cURL or fetch, and a signature debugger for Stripe, GitHub, Shopify, Slack and Standard Webhooks.
- **Answer:** custom responses (status, headers, body, delay) and verification handshakes (Slack, Microsoft Graph, Meta, Dropbox, Okta).
- **Deliver:** forwarding to any number of destinations with retries, a concurrency limit, pausing of failing destinations and a delivery timeline.
- **Replay:** send an event again, or edit it first, to a destination, any public URL or your laptop; send signed test events.
- **Your laptop:** the [`whq` CLI](docs/CLI.md) tunnels an endpoint's webhooks to a local app and replays them there.
- **Automate:** a [REST API](docs/API.md), CSV and JSON exports, and an [MCP server](docs/MCP.md) for coding agents.
- **Teams:** organizations with owners, admins and members, invitations, several workspaces, access tokens, two-factor authentication, sign-in with GitHub, Google or Microsoft, and an audit trail of every change.

## Documentation

- [Self-hosting](docs/SELF-HOSTING.md): running it, your domain, email, backups, upgrades.
- [Get started](docs/GETTING-STARTED.md): the first endpoint, webhook, forward and replay.
- Guides: [Endpoints](docs/guides/ENDPOINTS.md), [Forwarding](docs/guides/FORWARDING.md), [Replay](docs/guides/REPLAY.md), [Signatures](docs/guides/SIGNATURES.md), [Teams and access](docs/guides/TEAMS.md), [Limits and retention](docs/guides/LIMITS.md).
- Reference: [CLI](docs/CLI.md), [API](docs/API.md), [MCP server](docs/MCP.md), every setting in [`.env.example`](.env.example).
- Why it's built this way: [decision records](docs/decisions/README.md).

## Stack

| Layer | Choice |
|---|---|
| App | Rails 8.1 with Turbo and Stimulus; React + Ant Design components mounted with turbo-mount |
| Frontend build | Vite (vite_rails); plain CSS3 classes for reusable styles, Tailwind utilities for one-offs; self-hosted fonts |
| Ruby and Node | Ruby 4.0.9 and Node 24, managed by [mise](https://mise.jdx.dev) (`mise.toml`) |
| Database | PostgreSQL 17 (Solid Queue jobs live in the same database), plus a second database for the audit trail |
| Cache and live updates | Valkey (Redis-compatible) |
| Running it | One Docker image as web, jobs, events and deliveries processes (`Dockerfile`, `compose.yaml`) |
| Tests | RSpec, FactoryBot, WebMock, Capybara with Cuprite, SimpleCov |

## Development

You need [mise](https://mise.jdx.dev) and Docker.

```sh
mise install                # Ruby and Node from mise.toml
bin/setup                   # .env, gems, JavaScript packages, git hooks, Postgres and Valkey
                            # (docker compose up -d postgres valkey), the databases, then bin/dev
```

`bin/dev` starts the web server, the Vite dev server (instant reload for React and CSS), the job worker and the events and deliveries processes. The app's domain comes from `WHQ_DOMAIN` in `.env`: `webhookhq.test` by default, resolved to your machine by dnsmasq:

```sh
brew install dnsmasq
echo "address=/webhookhq.test/127.0.0.1" >> $(brew --prefix)/etc/dnsmasq.conf
sudo brew services start dnsmasq
sudo mkdir -p /etc/resolver && echo "nameserver 127.0.0.1" | sudo tee /etc/resolver/test
```

Then the app is at http://app.webhookhq.test:3000 (sign up at `/sign-up`) and ingest at http://in.webhookhq.test:3000. Without dnsmasq, set `WHQ_DOMAIN=localhost` and use http://app.localhost:3000; browsers resolve `*.localhost` on their own. In development, emails open at `/letter_opener` on the app instead of being sent.

If mise's precompiled Ruby fails to build native gems on macOS (for example `stdckdint.h` not found), compile Ruby from source: `MISE_RUBY_COMPILE=true mise install`.

### Local HTTPS

Some sign-in providers only call back to https URLs (Microsoft does), so the app can also run over https with a certificate from [mkcert](https://github.com/FiloSottile/mkcert). Make it once:

```sh
brew install mkcert nss     # nss lets Firefox trust it too
mkcert -install             # trusts mkcert's local certificate authority (asks for your password)
mkdir -p config/ssl
mkcert -cert-file config/ssl/development.pem -key-file config/ssl/development-key.pem \
  webhookhq.test www.webhookhq.test app.webhookhq.test in.webhookhq.test mcp.webhookhq.test localhost 127.0.0.1 ::1
```

`config/ssl` is git-ignored. Then start with `bin/dev --ssl` (or `bin/rails server --ssl` for the web server only): the app is at https://app.webhookhq.test:3000, and links, emails and sign-in callbacks use https (`https://app.webhookhq.test:3000/auth/<github|google|microsoft>/callback`). If `config/ssl` has no certificate, `--ssl` makes one with the commands above. Google only accepts redirect URIs on a public domain, so it can't call back to `webhookhq.test`, even over https.

### Theme and styles

Colours, fonts and sizes come from `app/javascript/theme/theme.json`. To change them, open the [Ant Design theme editor](https://ant.design/theme-editor), import that file, adjust, export, and replace it. Vite regenerates `app/javascript/styles/shared/tokens.css` (light and dark), the CSS variables our own classes and Tailwind use, so components and custom styles always match. Commit both files.

Reusable styles are plain CSS3 `wh-` classes in `app/javascript/styles/app/components/`, built from those variables. React components in `app/javascript/components/` are thin wrappers over single Ant Design elements, mounted from views with `turbo_mount`; their behaviour lives in Stimulus controllers. `app/javascript/CLAUDE.md` has the details.

### Tests and checks

```sh
bundle exec rspec           # specs (system specs need Chrome)
bin/rubocop                 # style
bin/conventions             # project conventions (lib/conventions.rb)
bin/ci                      # everything CI runs: style, conventions, specs, gem and npm audits, Brakeman
```

GitHub Actions runs the same checks on every push and pull request. The rules the code follows, for people and coding agents alike, are in the `CLAUDE.md` files, starting with [the root one](CLAUDE.md).

## Contributing

Contributions are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md) for setup, specs, conventions and the commit format. Open a pull request with a one-line title; we squash-merge it.

## Security

Please report vulnerabilities privately, as [SECURITY.md](SECURITY.md) describes, never in a public issue.

## License

[Functional Source License, Version 1.1, Apache 2.0 Future License](LICENSE.md) (FSL-1.1-ALv2), a [fair source](https://fair.io) license. You may use, change and self-host WebhookHQ for any purpose, including inside your company, except offering it to others as a competing commercial product or service. Each release becomes available under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0) two years after it is published.

Copyright 2026 Valostra Digital Ventures LLP.
