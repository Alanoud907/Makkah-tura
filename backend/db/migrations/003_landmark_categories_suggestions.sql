-- Migration 003: landmark categories (many-to-many), place relations, user suggestions (week 11).
-- STATUS: NOT APPLIED ANYWHERE. Requires explicit owner approval before running on any shared or
-- production database. Back up first: mysqldump -u <user> -p makkah_tura > backup_before_003.sql
-- Non-destructive: no row is deleted or changed in places, favorites, place_reviews or users.
-- Hotels keep their rows; they are tagged 'hotels' (show_on_landmark_map = 0) instead of deleted.
-- Target: MariaDB 10.4+. Idempotent (IF NOT EXISTS / INSERT IGNORE). Rollback: 003_*.rollback.sql
SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS `place_categories` (
  `category_key` varchar(40) NOT NULL,
  `name_ar` varchar(100) NOT NULL,
  `name_en` varchar(100) NOT NULL,
  `show_on_landmark_map` tinyint(1) NOT NULL DEFAULT 1,
  `sort_order` int(11) NOT NULL DEFAULT 0,
  PRIMARY KEY (`category_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO `place_categories` (`category_key`,`name_ar`,`name_en`,`show_on_landmark_map`,`sort_order`) VALUES
('historical','معالم تاريخية','Historical landmarks',1,1),
('mosques','مساجد','Mosques',1,2),
('museums_culture','متاحف ومراكز ثقافية','Museums & cultural centres',1,3),
('markets','أسواق','Markets',1,4),
('sacred_sites','مشاعر مقدسة','Holy sites',1,5),
('hotels','فنادق','Hotels',0,90);

-- One place, several categories, no duplicated place rows.
CREATE TABLE IF NOT EXISTS `place_category_links` (
  `place_id` int(11) NOT NULL,
  `category_key` varchar(40) NOT NULL,
  `is_primary` tinyint(1) NOT NULL DEFAULT 0,
  PRIMARY KEY (`place_id`,`category_key`),
  KEY `idx_pcl_category` (`category_key`),
  CONSTRAINT `fk_pcl_place` FOREIGN KEY (`place_id`) REFERENCES `places` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_pcl_category` FOREIGN KEY (`category_key`) REFERENCES `place_categories` (`category_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Map every existing place from its legacy text (same mapping as landmark_catalog.LEGACY_TO_KEY).
INSERT IGNORE INTO `place_category_links` (`place_id`,`category_key`,`is_primary`)
SELECT p.`id`,
       CASE TRIM(p.`category`)
         WHEN 'فنادق' THEN 'hotels' WHEN 'فندق' THEN 'hotels'
         WHEN 'دينية' THEN 'mosques' WHEN 'مسجد' THEN 'mosques' WHEN 'مساجد' THEN 'mosques'
         WHEN 'تاريخية' THEN 'historical' WHEN 'تاريخي' THEN 'historical'
         WHEN 'طبيعية' THEN 'historical' WHEN 'جبل' THEN 'historical'
         WHEN 'أسواق' THEN 'markets' WHEN 'سوق' THEN 'markets'
         WHEN 'متاحف' THEN 'museums_culture' WHEN 'متحف' THEN 'museums_culture'
         WHEN 'مشاعر' THEN 'sacred_sites'
       END, 1
FROM `places` p
WHERE TRIM(p.`category`) IN ('فنادق','فندق','دينية','مسجد','مساجد','تاريخية','تاريخي','طبيعية','جبل','أسواق','سوق','متاحف','متحف','مشاعر');

-- Related sites (e.g. Hira Cave lies on Jabal al-Nour). Records stay separate; nothing is merged.
CREATE TABLE IF NOT EXISTS `place_relations` (
  `place_id` int(11) NOT NULL,
  `related_place_id` int(11) NOT NULL,
  `relation` enum('located_on','part_of','related') NOT NULL,
  PRIMARY KEY (`place_id`,`related_place_id`),
  CONSTRAINT `fk_pr_place` FOREIGN KEY (`place_id`) REFERENCES `places` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_pr_related` FOREIGN KEY (`related_place_id`) REFERENCES `places` (`id`) ON DELETE CASCADE,
  CONSTRAINT `chk_pr_distinct` CHECK (`place_id` <> `related_place_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Hira Cave (7) located_on Jabal al-Nour (8): both descriptions in MySQL already state it.
-- Guarded by names so it is skipped on a database whose ids differ.
INSERT IGNORE INTO `place_relations` (`place_id`,`related_place_id`,`relation`)
SELECT h.`id`, n.`id`, 'located_on' FROM `places` h JOIN `places` n
WHERE h.`id` = 7 AND h.`name` = 'غار حراء' AND n.`id` = 8 AND n.`name` = 'جبل النور';

-- Places added from an approved suggestion start outside the recognition pool until field-checked.
ALTER TABLE `places` ADD COLUMN IF NOT EXISTS `recognition_enabled` tinyint(1) NOT NULL DEFAULT 1;

CREATE TABLE IF NOT EXISTS `place_suggestions` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `user_id` int(11) NOT NULL,
  `name` varchar(150) NOT NULL,
  `name_normalized` varchar(150) NOT NULL,
  `category_key` varchar(40) NOT NULL,
  `description` text NOT NULL,
  `latitude` decimal(10,7) NOT NULL,
  `longitude` decimal(10,7) NOT NULL,
  `source_url` varchar(500) DEFAULT NULL,
  `status` enum('pending','approved','rejected') NOT NULL DEFAULT 'pending',
  `decision_reason` text DEFAULT NULL,
  `reviewed_by` int(11) DEFAULT NULL,
  `reviewed_at` datetime DEFAULT NULL,
  `approved_place_id` int(11) DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  KEY `idx_ps_status` (`status`,`created_at`),
  KEY `idx_ps_user` (`user_id`),
  KEY `idx_ps_name` (`name_normalized`),
  CONSTRAINT `fk_ps_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_ps_reviewer` FOREIGN KEY (`reviewed_by`) REFERENCES `users` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_ps_category` FOREIGN KEY (`category_key`) REFERENCES `place_categories` (`category_key`),
  CONSTRAINT `fk_ps_place` FOREIGN KEY (`approved_place_id`) REFERENCES `places` (`id`) ON DELETE SET NULL,
  CONSTRAINT `chk_ps_decided` CHECK (`status` = 'pending' OR `reviewed_at` IS NOT NULL),
  CONSTRAINT `chk_ps_reason` CHECK (`status` <> 'rejected' OR `decision_reason` IS NOT NULL)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Suggestion photos live in MySQL (not on the app disk): Blitz wipes the container disk on restart,
-- the managed database keeps them and backs them up nightly. One optional photo per suggestion, <= 5 MB.
CREATE TABLE IF NOT EXISTS `place_suggestion_images` (
  `suggestion_id` int(11) NOT NULL,
  `mime` varchar(20) NOT NULL,
  `data` mediumblob NOT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`suggestion_id`),
  CONSTRAINT `fk_psi_suggestion` FOREIGN KEY (`suggestion_id`) REFERENCES `place_suggestions` (`id`) ON DELETE CASCADE,
  CONSTRAINT `chk_psi_mime` CHECK (`mime` IN ('image/jpeg','image/png','image/webp'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
