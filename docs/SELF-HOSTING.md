# Self-hosting

WebhookHQ is one Rails app in one Docker image, run as four processes (web, jobs, events, deliveries) next to PostgreSQL and Valkey. `compose.yaml` runs all of it, plus Mailpit to catch its emails, on your machine with one command. This guide starts it, signs you up, sends the first webhook through it, and then covers putting it on your own domain, email, backups, upgrades and retention.

## Start it

You need Docker with Compose v2.24 or later, and the repository:

```sh
git clone https://github.com/webhook-hq/webhookhq-oss.git
cd webhookhq-oss
```

Create `.env` with the app's secret, made by `openssl`, and point email at Mailpit:

```sh
cat > .env <<EOF
WHQ_APP_SECRETS='{"secret_key_base": "$(openssl rand -hex 64)"}'
WHQ_SMTP='{"address": "mailpit", "port": 1025}'
EOF
```

Keep this file, and keep it private. The secret key base encrypts signing secrets, destination URLs and two-factor secrets in the database: if it changes or is lost, they can't be read again.

Then build and start everything:

```sh
docker compose build web    # one image for web, jobs, events and deliveries
docker compose up -d
docker compose ps        # wait until web says (healthy)
```

The first start creates both databases (the app's and the audit trail's) and loads their schema, which takes a minute. Then:

| | |
|---|---|
| The app | http://app.localhost:8080 |
| Webhook URLs | `http://in.localhost:8080/<organization>/<endpoint>` |
| The MCP server | http://mcp.localhost:8080/v1/mcp |
| Emails it sent (Mailpit) | http://localhost:8025 |

Browsers and curl resolve `*.localhost` to your machine by themselves, so there's nothing to add to `/etc/hosts`. (A tool that doesn't can be given `127.0.0.1 app.localhost in.localhost mcp.localhost` in `/etc/hosts`.) To use another port than 8080, set `WHQ_PUBLIC_PORT` in `.env`; Postgres, Valkey and Mailpit are published on `127.0.0.1` only, on `POSTGRES_PORT`, `VALKEY_PORT` and `MAILPIT_PORT` (5432, 6379, 8025) if those are taken.

Run it from its own clone, as above. A checkout you also use for development has a `.env` made from `.env.example`, whose development settings (`WHQ_DOMAIN=webhookhq.test`, ports, database names) would reach the containers and make the app refuse `app.localhost`.

`docker compose logs -f web` shows what the app is doing: one line per webhook, delivery and job, each with its request id.

## The first sign-up

1. Open http://app.localhost:8080/sign-up and sign up with your name, email and a password (at least 12 characters).
2. Open Mailpit at http://localhost:8025 and click the link in **Confirm your email for WebhookHQ**.
3. Sign in. **Set up your organization** asks for its name (it becomes the first part of every webhook URL, like `acme`), and you land in its Default workspace as its owner.

Anyone who can reach the app can sign up and make their own organization; they only see yours if you invite them (**Settings → Members → Invite someone**).

## The first webhook

On the workspace page, click **New endpoint**, name it ("Stripe") and click **Create endpoint**. Its page shows its URL; send something to it:

```sh
curl -i -X POST http://in.localhost:8080/acme/stripe \
  -H "Content-Type: application/json" \
  -d '{"type": "payment_intent.succeeded", "id": "evt_123"}'
```

WebhookHQ answers `200` with an `X-WebhookHQ-Request-Id` header, and the webhook appears on the endpoint's page within a couple of seconds. From there, [Get started](GETTING-STARTED.md) shows how to inspect, forward and replay it.

A provider on the internet (Stripe, GitHub) can't reach `localhost`: for that, put WebhookHQ on a domain (next section), or forward from a real WebhookHQ to your laptop with the CLI.

## The CLI and agents against your instance

The [`whq` CLI](CLI.md) talks to the hosted service unless told otherwise. Point it at yours, then sign in with an access token from **Settings → Access tokens**:

```sh
export WHQ_API_URL=http://app.localhost:8080    # or https://app.<your domain>
whq login
whq listen 3000 --endpoint stripe
```

Coding agents connect to the [MCP server](MCP.md) at `http://mcp.localhost:8080/v1/mcp` (or `https://mcp.<your domain>/v1/mcp`) with the same tokens.

## On your own domain

WebhookHQ serves five hosts under one domain: `app.`, `in.` and `mcp.`, and the bare domain and `www.`, which redirect to the app's sign-in. With `example.com`:

1. **DNS:** point `example.com` and `*.example.com` (or the four names) at the server.
2. **TLS:** run a reverse proxy in front (Caddy, nginx, Traefik, or a load balancer or CDN) with a certificate for those names, forwarding to port 8080 with the original `Host` header, `X-Forwarded-For` and `X-Forwarded-Proto`. WebSockets on `app.example.com/cable` must pass through: the live event list and the CLI's tunnel use them. Allow at least 30 seconds per request (the MCP server's `wait_for_webhook` waits up to 25), and request bodies of 2 MB.
3. **Settings,** in `.env`:

   ```sh
   WHQ_DOMAIN=example.com
   WHQ_SSL=true            # links, cookies and redirects use https
   WHQ_PUBLIC_PORT=        # empty: people reach it on 443, not 8080
   ```

   A proxy on the same machine or Docker network is trusted already. If a CDN or load balancer with public addresses connects to the app, list its ranges in `WHQ_TRUSTED_PROXIES` (comma-separated CIDRs), so the app reads the visitor's address from `X-Forwarded-For` for rate limits and each webhook's sender IP.

4. `docker compose up -d` again to apply them.

With `WHQ_PUBLIC_PORT` empty, compose still publishes the app on 8080 for the proxy. Change Postgres's password in `compose.yaml` (both `POSTGRES_PASSWORD` and the two `WHQ_*_DATABASE` values) before the first start if other people can log in to the server; it's only published on `127.0.0.1`. To use a managed Postgres or Valkey instead of the containers, set `WHQ_APP_DATABASE`, `WHQ_AUDIT_DATABASE`, `WHQ_DATABASE_SSLMODE` and `WHQ_REDIS_URL` under `x-app` in `compose.yaml` and drop the `postgres`/`valkey` services.

Sign in with GitHub, Google or Microsoft appears once its OAuth app's credentials are set, such as `WHQ_GITHUB_OAUTH='{"client_id": "...", "client_secret": "..."}'`, with the callback URL `https://app.example.com/auth/github/callback` (`google`, `microsoft`). Every setting is described in [`.env.example`](../.env.example).

## Email

WebhookHQ sends a few emails: confirming a new account's address, password resets and unlocks, invitations and a paused destination. Links in them point at `app.<domain>`. They go out through an SMTP server (your provider's, or Mailpit while trying it out), set in `.env`:

```sh
WHQ_SMTP='{"address": "smtp.example.com", "port": 587, "user_name": "...", "password": "...", "authentication": "plain"}'
WHQ_MAILER_FROM='WebhookHQ <noreply@example.com>'
WHQ_SUPPORT_EMAIL=admin@example.com    # where replies go; default support@<domain>
```

`enable_starttls`, `tls` and `domain` are accepted too, as in Action Mailer's SMTP settings.

Failed sends are retried for a few hours when the server can't take them yet, not when it refuses them.

**Without email** (`WHQ_SMTP` unset), nothing is sent, and what needs an email doesn't happen on its own:

- New accounts can't follow a confirmation link, so they can't sign in until you confirm them: `docker compose exec web bin/rails runner 'User.find_by!(email: "ada@example.com").confirm'`. Accounts made with GitHub, Google or Microsoft are confirmed by the provider and don't need this.
- Invitations are saved but never arrive, and the link is only in the email. Have the person sign up (and confirm them as above), then add them: `docker compose exec web bin/rails runner 'Organization.find_by!(slug: "acme").memberships.create!(user: User.find_by!(email: "bo@example.com"), role: "member")'` (`owner`, `admin` or `member`).
- Password resets and unlock links can't be used; set a password from `docker compose exec web bin/rails console` instead.
- Paused destinations still show on the endpoint's page.

## Backups

Everything WebhookHQ keeps is in Postgres: the app's database (`webhookhq`) and the audit trail's (`webhookhq_audit`), stored in the `postgres` volume. Back up both, together with `.env`:

```sh
docker compose exec -T postgres pg_dump -U postgres -Fc webhookhq > webhookhq.dump
docker compose exec -T postgres pg_dump -U postgres -Fc webhookhq_audit > webhookhq_audit.dump
```

To restore into a fresh install, start only Postgres (`docker compose up -d postgres`), restore both dumps with `pg_restore -U postgres --create -d postgres`, then `docker compose up -d`. Valkey holds only caches and counters and needs no backup. The `ingest-spool` volume holds webhooks that arrived while Postgres was unavailable, until the jobs process moves them into it (every minute); it's normally empty.

## Upgrades

```sh
git pull
docker compose build web
docker compose up -d
```

This builds the new image once (the four app services share it; `up --build` would build it four times at once, which Docker can fail on) and recreates the containers. The web container runs new migrations as it starts (`db:prepare`), before it serves requests, and the other processes start once it's healthy. Webhooks that arrive while web restarts aren't answered, so providers retry them; keep upgrades short, and back up first.

## Retention

Events and their deliveries are kept for 30 days, then deleted each night. `WHQ_RETENTION_DAYS` changes it:

```sh
WHQ_RETENTION_DAYS=90
```

Every event keeps its body and headers in Postgres until it's deleted, so a longer retention needs room for them: bodies are up to 2 MB each. The audit trail's versions are kept for a year.

## What's not included

This edition is the whole webhook product: capture, the live view, search, custom responses, forwarding with retries, replay, signatures, test events, instant bins, the CLI tunnel, the API, exports and the MCP server, for as many organizations, members, workspaces and endpoints as you like. It has no limits or plans to manage.

The hosted service at webhookhq.dev also runs things that only make sense there: billing and plans; team features for larger organizations (per-workspace access with workspace roles, sharing an event by link or email, joining by company email domain, and an audit log page; here every member opens every workspace, and the audit trail is in the logs and the audit database); AI explanations of webhooks; and a support console for its staff.
