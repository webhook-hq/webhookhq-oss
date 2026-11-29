# 0002. Rails, with a minimal ingest path

Status: accepted, 2026-10-25 (ingest path narrowed 2026-10-27)

## Context

The previous app felt slow at ingesting webhooks, and a Spring/Kafka rewrite was tried. The slowness came from the request doing about a dozen database writes plus synchronous Turbo renders per webhook, not from Ruby. A first version of this app queued a Solid Queue job per webhook; `script/benchmark/run` showed the per-job overhead capped processing below 500 webhooks a second.

## Decision

Stay on Rails, and keep the ingest request to one cached endpoint lookup and one insert, then reply. Everything else (classifying the event, live updates, forwarding) happens afterwards in batches (0003). Never answer webhook senders with a 5xx: if Postgres is down, spool the webhook and still reply 200.

## Consequences

One language and framework for the whole product. Changes to the ingest path are benchmarked (targets in `app/controllers/ingest/CLAUDE.md`). Features that would need work during the request (template rendering, broadcasts, extra queries) are designed to run after it instead. Holding requests open for the tunnel's live mode is left to a separate Go gateway.

## Revisit if

Benchmarks on production hardware miss the targets with the path already minimal.
