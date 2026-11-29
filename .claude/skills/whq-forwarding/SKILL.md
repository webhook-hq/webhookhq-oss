---
name: whq-forwarding
description: Change how WebhookHQ delivers webhooks to people's servers: destinations, deliveries, the delivery queue, bin/deliveries (Forwarding::*), retries and pausing, replay and edited requests, tunnel deliveries. Covers outbound safety (no private addresses, timeouts, no held connections) and the specs.
---

# Forwarding

Rules: `app/models/forwarding/CLAUDE.md` (how it works and the rules), `app/models/CLAUDE.md` (Edit and replay), `app/models/CLAUDE.md` (Tunnels). Worked example: `spec/models/forwarding/flow_spec.rb`, which walks an event from processing to delivered, retried and paused.

## Rules that must hold

1. **Never connect to private, local or metadata addresses.** Every outbound request goes through `Forwarding::Address`: resolve the host, check every address, connect to the checked IP (DNS rebinding). This includes replays to a URL someone typed. Development may allow private addresses (`config.x.forwarding.allow_private_addresses`); nothing else may.
2. **Never hold a database connection during an HTTP call.** Read what you need, release the connection, send, then record the result (in batches in `Forwarding::Recorder`; `ReplayJob` gives its connection back first).
3. **Never send from the web request.** A request a person starts from a page (replay, test request) is queued as a job (like `ReplayJob`, which gives its connection back before sending); the page shows the result when the job records it (a live update or a reload), never by waiting on the destination.
4. **Timeouts around 10 seconds, no redirects**, only the first 16 KB of a response kept.
5. **Safe to repeat**: every request carries `Idempotency-Key` (the delivery id) and `X-WebhookHQ-Event-Id`, `-Delivery-Id`, `-Attempt`. A lease that expires is sent again; receivers dedupe.
6. **Bounded pressure**: at most `max_in_flight` per destination (`Forwarding::Claim`); retries after 30 s, 5 min, 30 min honouring `Retry-After` (`Forwarding::Schedule`), then failed; an hour of continuous failure pauses the destination, and its deliveries wait until it's resumed.
7. **Requests keep the sender's** method, headers and body, minus connection and proxy headers and the masked endpoint secret, with the event's path and query appended. Destination headers replace the sender's of the same name; connection headers and `X-WebhookHQ-*` can't be set.
8. **Secrets**: destination URLs and headers are encrypted, masked on the endpoint page, shown only on a `no_store` edit page, and kept out of logs and audit versions (only the host).
9. **Deliveries are created in the same transaction** as the event's processing (`Forwarding::Enqueue` from `EventProcessor`), so nothing is sent twice or missed.

## Specs

- Model specs in `spec/models/forwarding/` (flow, client, address, request); request specs in `spec/requests/app/forwarding_spec.rb` and `event_replays_spec.rb`.
- WebMock blocks the network: `stub_request(:post, url).to_return(...)`; host names resolve to a public address in specs, so address checks are exercised with explicit private addresses (`10.1.2.3`, `169.254.169.254`, `::1`, a host resolving to a public and a private address) in `address_spec.rb`.
- Use `travel` for the retry schedule and pausing.
- For anything people click (retry, replay, pause/resume), a system spec (`spec/system/destinations_and_replay_spec.rb`).

## Checklist

- [ ] Every outbound request through `Forwarding::Address`, connecting to the checked IP
- [ ] Requests people start from a page are sent from a job, not the web request
- [ ] No database connection held during HTTP; timeouts; no redirects
- [ ] Idempotency headers; concurrency, retry and pause rules intact
- [ ] Secrets encrypted, masked and out of logs and versions
- [ ] Specs with stubbed destinations, including a private-address case where relevant
