# 0006. Events partitioned by day, without foreign keys

Status: accepted, 2026-10-27

## Context

Events and deliveries are most of the data. Retention is a setting (`WHQ_RETENTION_DAYS`), and erasure requests must actually remove data. Deleting millions of rows is slow and bloats tables.

## Decision

`events` and `deliveries` are partitioned by day on `received_at`. `EventRetention` drops days older than the retention as whole partitions (instant) and deletes what's left before the cutoff in batches. They have no foreign keys: `PurgeEventsJob` removes the events and deliveries of deleted endpoints, workspaces and organizations, and nothing outlives the retention. Events carry `organization_id` so one organization's data can be found, exported or erased.

## Consequences

Retention and erasure are cheap. The database doesn't enforce that an event's endpoint exists, so the purge jobs must. Partitions are created ahead of time by `EventPartitions` and left out of `db/structure.sql`.

## Revisit if

A single day's partition gets too large to handle.
