---
name: whq-ingest
description: Change anything on or near WebhookHQ's webhook ingest path (in.<domain>/<organization>/<endpoint>): Ingest::WebhooksController, Ingest::Receiver, Endpoint.lookup, EndpointAuth, EndpointResponse, IngestFallback, IngestRawBody, or what EventProcessor does after the insert. Covers the hot-path rules, URL compatibility and the benchmark.
---

# Ingest

Rules: `app/controllers/ingest/CLAUDE.md` (the hot path), `app/models/CLAUDE.md` (Endpoints and events), decisions 0002, 0003 and 0005. People configure these URLs in providers they can't easily change, and senders retry or give up on errors, so this path is held to stricter rules than the rest of the app.

## Before changing anything

Ask whether the work can happen **after** the insert instead. Classification, deliveries, tunnel messages and live updates all belong in `EventProcessor` (`bin/events`, batched), never in the request.

## Rules

1. The request does one cached endpoint lookup (`Endpoint.lookup`) and one insert (`Ingest::Receiver.store`), then replies. No other queries, no jobs per webhook, no template rendering, no broadcasts, no logging of payloads, headers or signatures.
2. Anything the reply needs (authentication, custom response) travels in the cached lookup (`Endpoint#lookup_response` and friends). Changing what's cached means expiring it wherever it can change (endpoints expire it with callbacks when they change or are destroyed).
3. Never answer a sender with a 5xx. If Postgres fails, `IngestFallback` spools the webhook and the reply is still 200.
4. URLs never change format, never stop working, never reach another organization: an endpoint's slug locks once it has received events, old organization slugs stay as aliases, deleted organizations' slugs stay retired.
5. Replies can't host pages or redirect: `nosniff`, `Content-Security-Policy: sandbox`, and `Location`, `Refresh`, `Set-Cookie` and security headers can't be set in a custom response.
6. The body is stored byte for byte; `IngestRawBody` keeps Rails from parsing it and filters every parameter from logs on the ingest host.

## Specs

`spec/requests/ingest/webhooks_spec.rb` and `responses_spec.rb` (`host! ingest_host`): what's stored, the reply, authentication, the fallback. Add examples for the change, including that nothing extra happens in the request (no job enqueued, no extra query where that's the point).

## Benchmark

Any change to the request path is benchmarked:

```sh
script/benchmark/run                      # 500/s for 60 s, then a 2,000/s burst
RATE=1000 DURATION=30 script/benchmark/run
```

Production mode against a throwaway `webhookhq_bench` database (needs `docker compose up -d postgres valkey`). Targets: 500/s sustained with p99 under 50 ms, and the 2,000/s burst. Put the before and after numbers in the pull request; a regression is a reason not to merge. Laptop numbers are a guide, not server sizing.

## Checklist

- [ ] Work that can happen after the insert moved to `EventProcessor`
- [ ] Still one lookup and one insert; nothing logged; never a 5xx
- [ ] Cached lookup data expired wherever it changes
- [ ] URL compatibility kept
- [ ] Ingest request specs
- [ ] Benchmark before and after in the pull request
