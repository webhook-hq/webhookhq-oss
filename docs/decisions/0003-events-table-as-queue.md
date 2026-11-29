# 0003. The events table is its own queue

Status: accepted, 2026-10-27

## Context

Each webhook needs work after it's stored: working out its type and sender, refreshing open pages, creating deliveries for destinations and tunnels. A job per webhook was too slow (0002).

## Decision

Ingest inserts the event with `processed_at` NULL. `EventProcessor` (`bin/events`) claims unprocessed events in batches of 250 with `FOR UPDATE SKIP LOCKED` and does all of that work per batch in one transaction. Live updates are scheduled after commit and batched per endpoint.

## Consequences

No queue system between ingest and processing; several `bin/events` processes can run side by side. Anything that must happen for every event belongs in `EventProcessor`, never in the ingest request or in a per-event job. Event type and sender are filled in shortly after arrival, not at ingest.

## Revisit if

Processing can't keep up with ingest even with several processors.
