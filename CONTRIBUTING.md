# Contributing to WebhookHQ

Thanks for helping. Bug reports, fixes, docs and features are all welcome. For anything bigger than a small fix, open an issue first to agree on the approach: WebhookHQ is webhooks only ([decision 0001](docs/decisions/0001-webhooks-only.md)), and the [decision records](docs/decisions/README.md) explain choices that a change might undo without meaning to.

Security problems don't go in issues: see [SECURITY.md](SECURITY.md).

## Set up

You need [mise](https://mise.jdx.dev) (for Ruby and Node) and Docker (for Postgres and Valkey).

```sh
mise install
bin/setup        # .env from .env.example, gems, npm packages, git hooks,
                 # docker compose up -d postgres valkey, the databases, then bin/dev
```

`bin/setup --skip-docker` uses Postgres and Valkey of your own instead (set `WHQ_APP_DATABASE` and `WHQ_REDIS_URL` in `.env`). The [README](README.md#development) covers local domains, https and the theme.

## How the code is organised

The rules live next to the code, in `CLAUDE.md` files written for people and coding agents alike: [the root one](CLAUDE.md) for what applies everywhere (hosts, tenancy, audit, logging, settings, tests), and one per area (`app/models/`, `app/controllers/`, `app/controllers/ingest/`, `app/models/forwarding/`, `app/views/`, `app/javascript/`, `app/mailers/`, `db/`). Read the area's file before changing something there. `.claude/skills/` has step-by-step guides for the common kinds of change (a route, a page, a component, a model, ingest, forwarding, specs), starting with `whq-feature`.

A few rules matter most:

- **Tenant isolation.** Load records only through the signed-in member's organization (`current_organization`, `current_workspace`); anything else is a 404.
- **Ingest stays minimal:** one cached lookup and one insert, never a 5xx to a sender. Changes to that path come with `script/benchmark/run` numbers.
- **No payloads, headers, secrets or personal data in logs,** and every new route has an audit message in `config/audit.yml`.
- **Settings are `WHQ_` environment variables** read through `WhqEnv`, listed in `.env.example` with a default that works on localhost.
- **Migrations are append-only:** a new migration for every change, listed in `db/migrations.lock` (`db/CLAUDE.md`).

## Specs and checks

Every change comes with specs that fail without it: request specs for controllers, model specs for rules, system specs (headless Chrome) for anything a person does in the browser. A bug fix starts with a spec that reproduces the bug.

```sh
bundle exec rspec    # the specs
bin/rubocop          # style
bin/conventions      # project conventions that a pattern can check (lib/conventions.rb)
bin/ci               # all of it, plus the gem and npm audits and Brakeman, as CI runs it
```

Never skip, delete or loosen a spec or a check to get green; if one is wrong, say why in the pull request. UI changes are checked in a browser at desktop and phone width, in light and dark (`script/browser_check`), with screenshots in the pull request.

## Pull requests

1. Fork the repository, make your change on a branch, and commit however you like.
2. Open a pull request. Give it a one-line [Conventional Commits](https://www.conventionalcommits.org) title, lowercase, no full stop, at most 72 characters (`feat(ingest): store raw body before parsing`, `fix: show the retry time in the delivery timeline`; types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`). CI checks it; we can fix it for you.
3. Say what changed and why, and how you checked it (specs, screenshots, benchmark numbers). Update the docs your change affects: the area's `CLAUDE.md`, the guides in `docs/`, and `.env.example` for a new setting.
4. When CI is green and it's reviewed, we squash-merge it: your pull request becomes one commit on `main`, with you as its author.

## License

WebhookHQ is published under the [Functional Source License](LICENSE.md) (FSL-1.1-ALv2). By opening a pull request, you confirm you have the right to contribute it, and you license it to Valostra Digital Ventures LLP and everyone else under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0), in addition to the repository's license. That lets us ship your change both here and in the hosted WebhookHQ service. You keep the copyright, and there's nothing to sign.
