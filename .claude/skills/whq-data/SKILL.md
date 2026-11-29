---
name: whq-data
description: Add or change a WebhookHQ model, table, column, index or association, including migrations, structure.sql, encryption, audit versions and tenant scoping. Use for anything under app/models or db/.
---

# Models and migrations

Rules: `db/CLAUDE.md` (migrations, partitions, the audit database), `app/models/CLAUDE.md` (the domain), root `CLAUDE.md` (Audit; Data, privacy and security). Worked examples: the `tunnels` table in `db/structure.sql` and `app/models/tunnel.rb`, `app/models/destination.rb`.

## Migrations

1. A new migration for every change, never an edit to a merged one (`db/CLAUDE.md`): `bin/rails g migration AddNotesToDestinations` makes `db/migrate/<UTC timestamp>_add_notes_to_destinations.rb` (a new table: `CreateThings`; the audit database: `--database audit`, in `db/audit_migrate/`). Then add its line to `db/migrations.lock`: `bin/conventions` prints it. Old and new code both have to work with it, since installs run it before the new code serves requests: add a column nullable (or with a default) and backfill in a later migration; rename or remove only after the code stops using the old one. Data changes are migrations in SQL, not models.
2. Shape: `create_table :things, id: :uuid`; `t.references :organization, null: false, foreign_key: { on_delete: :cascade }, type: :uuid`; `null: false` and defaults where they're always set; a short comment after columns whose meaning isn't obvious; a comment above the class saying what the table holds. Indexes for every lookup and every foreign key that's queried (partial indexes for "open"/"pending" rows, like tunnels). Events and deliveries are partitioned by day and have no foreign keys.
3. Run it, development first and test last, so the dump comes from the test database:
   ```sh
   bin/rails db:migrate
   RAILS_ENV=test bin/rails db:migrate
   git diff db/structure.sql db/audit_structure.sql   # only this migration's change
   ```
4. Roll it back and forward once unless it's marked irreversible: `bin/rails db:rollback:primary` then `bin/rails db:migrate` (`db:rollback:audit` for the audit database). A bare `db:rollback` refuses to run, since the app has two databases.
5. `strong_migrations` blocks unsafe operations: follow its advice; never disable it.

## Models

- A comment above the class: what it is and the one or two rules that matter (see `Destination`).
- Belongs to the tenant: `organization_id` on everything people own (events too), and `workspace_id` below workspaces. Queries go through `current_organization`/`current_workspace` associations.
- Secrets: tokens and keys stored only as SHA-256 digests (shown once); signing secrets, destination URLs and headers with `encrypts`. A new secret or encrypted column goes in `AuditVersion::Serializer::MASKED` (`app/models/audit_version.rb`) so it never reaches the audit trail, and in `config/initializers/filter_parameter_logging.rb` so the form submitting it never writes it to the request log.
- History: organization-owned records `include Versioned` and call `versioned ignore: %i[...]` for columns that change on their own (counters, last-used times). Skip instant bins with `unless:`.
- `normalizes` for whitespace and case; validations with messages that use the field's label ("URL can only use…"); a label for the column in `config/locales/en.yml` (`activerecord.attributes`) when the column name isn't what the page calls it.
- Deleting data really deletes it (no soft deletes); purges for partitioned data go through `PurgeEventsJob`/`EventRetention`.

## Specs

Model specs in `spec/models/<model>_spec.rb` for validations, normalizations, scopes and anything with a rule; a factory in `spec/factories/` for new models. Never create records in the test database outside specs (preview data goes in development).

## Checklist

- [ ] A new migration, listed in `db/migrations.lock`, safe with the old code; UUIDs, foreign keys, indexes
- [ ] `structure.sql` (and `audit_structure.sql`) regenerated from the test database
- [ ] Rolled back and forward once
- [ ] Tenant column and scoped queries; digests or `encrypts` for secrets, masked in versions and filtered from logs
- [ ] `Versioned` for organization records
- [ ] Model specs and a factory
