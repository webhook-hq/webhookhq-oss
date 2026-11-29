# 0004. Solid Queue in the primary database

Status: accepted, 2026-10-26

## Context

Rails 8 suggests a separate database for Solid Queue. Much of WebhookHQ's work is "save this and queue that": an event and its deliveries, an invitation and its email.

## Decision

Solid Queue's tables live in the primary database, so saving a record and queuing its jobs happen in one transaction.

## Consequences

A job is never queued for a row that was rolled back, and a saved row never misses its job. Queue traffic shares the primary's capacity, which is why the hot paths avoid per-webhook jobs (0002, 0003).

## Revisit if

Job traffic measurably slows the primary.
