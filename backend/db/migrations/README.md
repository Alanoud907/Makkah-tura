# Database migrations

`backend/db/schema.sql` mirrors the production structure (baseline, treated as 001) and is not edited.
Structural changes live here as numbered files, each with a matching `.rollback.sql`.

| File | Adds | Status |
|---|---|---|
| `002_heritage_adhkar.sql` | `place_heritage`, `adhkar` with `review_status`/`reviewed_by`/`reviewed_on` | Not applied anywhere |

## Rules

- **Owner approval is required** before applying any migration or rollback to a shared, cloud or
  production database. Tests only use a throwaway local `mariadb:11.4` container.
- Back up first: `mysqldump -u <user> -p makkah_tura > backup_before_002.sql`.
- Apply in order, against the app database, from the repository root:
  `mysql -u <user> -p makkah_tura < backend/db/migrations/002_heritage_adhkar.sql`
- Rollback only on approval: `mysql -u <user> -p makkah_tura < backend/db/migrations/002_heritage_adhkar.rollback.sql`
  (drops the two tables and their rows).
- Files are idempotent and target MariaDB 10.4+.

## Review gate (002)

New rows default to `review_status = 'pending'`. `GET /places/<id>/heritage` and `GET /adhkar`
return only `approved` rows, and a CHECK constraint refuses `approved` without `reviewed_by` and
`reviewed_on`. Religious or historical text must be reviewed by a named person before it is
marked approved. Loading content (for example the Base44 drafts in
`docs/delivery/sql/migration_DRAFT_2026-10-31/05_*`) is a separate, separately approved data step.
Before the migration is applied, both endpoints answer 200 with `"available": false`.

Verified by `backend/tests/test_heritage_adhkar.py` (the integration part runs only when Docker
and the local `mariadb:11.4` image are present; it removes its container).
