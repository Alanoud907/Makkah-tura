-- Migration 002: place_heritage + adhkar (Base44 PlaceHeritage / Dhikr), with a review gate.
-- STATUS: NOT APPLIED ANYWHERE. Requires explicit owner approval before running on any shared or
-- production database. backend/db/schema.sql (production structure) is intentionally unchanged.
-- Target: MariaDB 10.4+ (uses ADD COLUMN IF NOT EXISTS / ADD CONSTRAINT IF NOT EXISTS).
-- Apply against the app database:  mysql -u <user> -p makkah_tura < backend/db/migrations/002_heritage_adhkar.sql
-- Idempotent: safe to run twice. Also upgrades tables created earlier from the draft
-- docs/delivery/sql/migration_DRAFT_2026-10-31/04_optional_schema_APPROVAL.sql.txt (no review columns).
-- Every row starts as review_status='pending'; the API (GET /places/<id>/heritage, GET /adhkar)
-- publishes only 'approved' rows, and 'approved' requires reviewed_by + reviewed_on (CHECK below).
SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS `place_heritage` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `place_id` int(11) NOT NULL,
  `origin_ar` text DEFAULT NULL,
  `origin_en` text DEFAULT NULL,
  `history_ar` text DEFAULT NULL,
  `history_en` text DEFAULT NULL,
  `significance_ar` text DEFAULT NULL,
  `significance_en` text DEFAULT NULL,
  `source_ar` text DEFAULT NULL,
  `source_en` text DEFAULT NULL,
  `base44_id` varchar(32) DEFAULT NULL,
  `review_status` enum('pending','approved','rejected') NOT NULL DEFAULT 'pending',
  `reviewed_by` varchar(150) DEFAULT NULL,
  `reviewed_on` date DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_place_heritage_place` (`place_id`),
  CONSTRAINT `fk_place_heritage_place` FOREIGN KEY (`place_id`) REFERENCES `places` (`id`) ON DELETE CASCADE,
  CONSTRAINT `chk_place_heritage_reviewed` CHECK (`review_status` <> 'approved' OR (`reviewed_by` IS NOT NULL AND `reviewed_on` IS NOT NULL))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `adhkar` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `slug` varchar(60) NOT NULL,
  `title_ar` varchar(150) NOT NULL,
  `title_en` varchar(150) DEFAULT NULL,
  `text_ar` text NOT NULL,
  `text_en` text DEFAULT NULL,
  `meaning_ar` text DEFAULT NULL,
  `meaning_en` text DEFAULT NULL,
  `target` int(11) DEFAULT NULL,
  `sort_order` int(11) NOT NULL DEFAULT 0,
  `source` text DEFAULT NULL,
  `base44_id` varchar(32) DEFAULT NULL,
  `review_status` enum('pending','approved','rejected') NOT NULL DEFAULT 'pending',
  `reviewed_by` varchar(150) DEFAULT NULL,
  `reviewed_on` date DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_adhkar_slug` (`slug`),
  KEY `idx_adhkar_review_order` (`review_status`, `sort_order`),
  CONSTRAINT `chk_adhkar_reviewed` CHECK (`review_status` <> 'approved' OR (`reviewed_by` IS NOT NULL AND `reviewed_on` IS NOT NULL))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Upgrade path for tables created from the earlier draft (no-ops on tables created above).
ALTER TABLE `place_heritage`
  ADD COLUMN IF NOT EXISTS `review_status` enum('pending','approved','rejected') NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS `reviewed_by` varchar(150) DEFAULT NULL,
  ADD COLUMN IF NOT EXISTS `reviewed_on` date DEFAULT NULL,
  ADD CONSTRAINT IF NOT EXISTS `chk_place_heritage_reviewed` CHECK (`review_status` <> 'approved' OR (`reviewed_by` IS NOT NULL AND `reviewed_on` IS NOT NULL));

ALTER TABLE `adhkar`
  ADD COLUMN IF NOT EXISTS `review_status` enum('pending','approved','rejected') NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS `reviewed_by` varchar(150) DEFAULT NULL,
  ADD COLUMN IF NOT EXISTS `reviewed_on` date DEFAULT NULL,
  ADD INDEX IF NOT EXISTS `idx_adhkar_review_order` (`review_status`, `sort_order`),
  ADD CONSTRAINT IF NOT EXISTS `chk_adhkar_reviewed` CHECK (`review_status` <> 'approved' OR (`reviewed_by` IS NOT NULL AND `reviewed_on` IS NOT NULL));
