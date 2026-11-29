# 0005. Valkey, not Solid Cache or Solid Cable

Status: accepted, 2026-10-26

## Context

Rails 8's defaults keep the cache and Action Cable messages in the database (Solid Cache, Solid Cable). Ingest reads the endpoint lookup from the cache and counts bin limits and refused requests on every webhook.

## Decision

Use Valkey (Redis-compatible) for `Rails.cache`, Action Cable and rate limits. Solid Cache and Solid Cable were removed.

## Consequences

No database writes on the ingest path beyond the event itself. Valkey is one more service to run. Cache entries can disappear, so nothing is kept only in the cache.

## Revisit if

We drop Valkey altogether.
