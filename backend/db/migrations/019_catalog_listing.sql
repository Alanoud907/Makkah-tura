-- Existing detail, favorite and review records stay addressable by id.
-- Apply before deploying the Flask catalog query that reads this column.
ALTER TABLE places ADD COLUMN IF NOT EXISTS catalog_listed TINYINT(1) NOT NULL DEFAULT 1;
