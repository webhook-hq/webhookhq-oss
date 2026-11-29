# 0010. Audit with gems and a separate database

Status: accepted, 2026-10-28

## Context

Organizations need to see who changed what, and every action should leave a trace. A first version used our own audit table and code. An audit trail grows without end and would compete with the primary database for space and backups.

## Decision

Use established gems: action-audit for an audit line per action (in the log, in Rails' text format), paper_trail for versions of changed records. Versions are stored in a separate audit database (Rails multiple databases, `AuditRecord`). Secrets are masked as versions are written.

## Consequences

Less of our own code to maintain. Versions aren't part of the primary's transactions, so a rolled-back save can leave a version, and there are no foreign keys between the databases. Every route needs an audit message, enforced by a spec.

## Revisit if

The gems stop being maintained or can't meet a compliance requirement.
