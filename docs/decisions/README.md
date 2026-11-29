# Decisions

Why WebhookHQ is built the way it is. Rules say what to do (`CLAUDE.md` files); these records say why, so nobody undoes a choice without knowing what it was protecting. Read the relevant record before proposing a change to something it covers.

Gaps in the numbers are records about the hosted service and its cloud integrations, which this edition doesn't include.

A new architectural choice (a framework, a data store, a pattern the rest of the code depends on) gets a record in the same change, numbered next. Records aren't deleted: a replaced one gets `Status: replaced by NNNN`, and the new record says what changed.

| # | Decision |
|---|---|
| [0001](0001-webhooks-only.md) | Webhooks only, in an open-source, self-hosted edition |
| [0002](0002-rails-with-a-minimal-ingest-path.md) | Rails, with a minimal ingest path |
| [0003](0003-events-table-as-queue.md) | The events table is its own queue |
| [0004](0004-solid-queue-in-the-primary-database.md) | Solid Queue in the primary database |
| [0005](0005-valkey-not-solid-cache-or-cable.md) | Valkey, not Solid Cache or Solid Cable |
| [0006](0006-partitioned-events-without-foreign-keys.md) | Events partitioned by day, without foreign keys |
| [0007](0007-uuid-v4-primary-keys.md) | UUID v4 primary keys, not v7 |
| [0008](0008-server-rendered-pages-with-react-widgets.md) | Server-rendered pages with React widgets |
| [0009](0009-whq-environment-variables-and-json-secrets.md) | `WHQ_` environment variables and JSON secrets, no Rails credentials |
| [0010](0010-audit-with-gems-and-a-separate-database.md) | Audit with gems and a separate database |
| [0011](0011-social-sign-in-with-generic-openid-connect.md) | Social sign-in with generic OpenID Connect |
| [0018](0018-monochrome-brand.md) | Monochrome brand: the Bracket mark, ink and white, colour only for meaning, Geist |
| [0021](0021-mcp-server-on-the-official-sdk.md) | An MCP server on the official SDK, signed in with access tokens |
