# 0007. UUID v4 primary keys, not v7

Status: accepted, 2026-10-30

## Context

Primary keys are UUIDs so ids can't be guessed or counted. UUID v7 starts with a timestamp, which keeps indexes more compact. Events show a short id (`Event#short_id`), the first 7 hex characters of the id, like a short commit hash.

## Decision

UUID v4 (`gen_random_uuid()`) for every table.

## Consequences

Short ids stay distinct: with v7, events arriving close together would share their first characters, since those encode the time. Inserts into large indexes are slightly less local, which the daily partitions of events (0006) offset.

## Revisit if

Index size or insert speed on a large table becomes a measured problem; derive short ids from the random part first.
