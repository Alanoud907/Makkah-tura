-- Migration 013 (DRAFT, NOT APPLIED): Google Place IDs for the optional Google Maps rating card.
-- Only the place_id is stored (Google allows storing it); ratings and counts are never stored.
-- Idempotent. Production needs a backup and a separate approval.
SET NAMES utf8mb4;
CREATE TABLE IF NOT EXISTS `place_external_ids` (
  `place_id` int(11) NOT NULL,
  `provider` enum('google_places','wikidata','osm') NOT NULL,
  `external_id` varchar(255) NOT NULL,
  `verified_on` date NOT NULL,
  `source_url` varchar(500) NOT NULL,
  PRIMARY KEY (`place_id`,`provider`),
  UNIQUE KEY `uq_catalog_external` (`provider`,`external_id`),
  CONSTRAINT `fk_catalog_external_place` FOREIGN KEY (`place_id`) REFERENCES `places` (`id`) ON DELETE CASCADE,
  CONSTRAINT `chk_catalog_external_source` CHECK (`source_url` LIKE 'https://%')
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
