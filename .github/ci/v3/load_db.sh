#!/usr/bin/env bash
# Fresh throw-away database in the mk-db container: the repository's schema, public seed and migrations 003 and 004,
# then the two test copies in ./sql (hotels removed; places 18 and 19 removed) that the database tests expect.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo_db="$here/../../../backend/db"
q() { docker exec -i mk-db mariadb -uroot --default-character-set=utf8mb4 "$@"; }
q -e "DROP DATABASE IF EXISTS $DB; CREATE DATABASE $DB CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
for f in "$repo_db/schema.sql" "$repo_db/seed_public.sql" \
         "$repo_db/migrations/003_landmark_categories_suggestions.sql" "$repo_db/migrations/004_week11_landmarks_DATA.sql" \
         "$here/sql/005_remove_hotels.sql" "$here/sql/008_remove_hira_quran_museum.sql"; do
  sed -E '/^(CREATE DATABASE|USE )/Id' "$f" | q "$DB"
done
counts=$(q -N "$DB" -e "SELECT CONCAT((SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$DB'),' ',(SELECT COUNT(*) FROM places),' ',(SELECT COUNT(*) FROM users))")
echo "database rebuilt: tables places users = $counts"
test "$counts" = "18 13 0"
