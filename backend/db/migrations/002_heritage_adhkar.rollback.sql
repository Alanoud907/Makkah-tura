-- Rollback for migration 002 (place_heritage + adhkar).
-- DESTRUCTIVE: drops both tables and every heritage/adhkar row in them, including review decisions.
-- Requires explicit owner approval; take a backup first (mysqldump makkah_tura place_heritage adhkar).
-- No other table references these two, so dropping them does not touch places or any existing data.
-- Idempotent: safe to run twice. After rollback the API answers 200 with "available": false.
SET NAMES utf8mb4;

DROP TABLE IF EXISTS `place_heritage`;
DROP TABLE IF EXISTS `adhkar`;
