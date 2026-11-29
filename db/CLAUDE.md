# Database changes

Two databases: the primary (`db/migrate`, `db/structure.sql`) and the audit database for paper_trail's versions (`db/audit_migrate`, `db/audit_structure.sql`; root `CLAUDE.md`, Audit).

The schema starts from the two dumps, not from migrations: a new install loads them (`db:prepare` in `bin/setup` and the Docker entrypoint, which creates both databases), and `db/migrate`/`db/audit_migrate` hold only migrations written since (none yet: `bin/rails g migration` creates the folder, and `db/migrations.lock` is empty). The dumps list only those migrations in `schema_migrations`, so `bin/rails db:migrate` on a freshly loaded database does nothing.

- `strong_migrations` blocks unsafe migrations; follow its suggestions instead of disabling it.
- Every migration must work with both the old and the new code (expand, then contract in a later release): installs run migrations at boot (`db:prepare`) before the new code serves requests.
- Migrations are append-only: every schema or data change is a new migration (`bin/rails g migration AddNoteToDestinations`), never an edit to a merged one. An install records a migration as run and never reads its file again, so an edited migration changes `structure.sql` and the specs but never existing installs, and the code then fails on the missing column. `db/migrations.lock` lists every merged migration with its digest; `bin/conventions` (`migrations-locked`) fails an edited or deleted one, and a new one that isn't listed (it prints the line to add) or is dated before the newest listed. Never change or remove a line of the lock.
- Roll a new migration back with `bin/rails db:rollback:primary` (or `db:rollback:audit`): with two databases, a bare `db:rollback` refuses to run. It works on a database loaded from the dumps, since the dumps list only migrations written since.
- Data migrations (renaming a stored value, backfilling) are migrations too, in SQL rather than through models, which change after the migration is written.
- Add indexes concurrently. The events table is partitioned by day: daily partitions are created by `EventPartitions` and left out of the dump (`app/models/CLAUDE.md`, Endpoints and events).
- Schema changes dump to `db/structure.sql`, which needs `pg_dump`/`psql` (Homebrew `libpq`, on the PATH via `mise.toml`). Run the new migration on the development database (`bin/rails db:migrate`, which keeps its data), then on the test database (`RAILS_ENV=test bin/rails db:migrate`) last, so the dump comes from a database with nothing but migrations in it; `git diff db/structure.sql` should show only the migration's change.
- Use UUID primary keys.
