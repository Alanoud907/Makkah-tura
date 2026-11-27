# One-off Linux validation of pull request 12

Not meant to be merged. Run by `.github/workflows/v3-linux-validation.yml` on pushes to branch `ci/v3-final-linux-validation` only (final head of pull request 12).

| File | Purpose |
|---|---|
| `load_db.sh` | builds the throw-away MariaDB test database |
| `sql/` | statement-only test copies of migrations 005 and 008, which are not in the repository |
| `suite_runner.py` | runs the backend tests and prints counts and every non-passing test |
| `grid.py` | the 100-case hallucination grid inside the image, with a fake provider |
| `smoke.py` | black-box checks of the running image with generated pictures and synthetic accounts |

No secrets, no provider key, no deployment. The containers run on an internal network without outbound access.
Migration 006 (image credits table) is left out: no test needs it and the application works without the table.
