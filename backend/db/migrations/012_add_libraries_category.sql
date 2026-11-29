-- Migration 012 (DRAFT, NOT APPLIED): sixth landmark category `libraries` + the six official Arabic/English names (V4, 2026-11-24).
-- Needed together with backend/landmark_catalog.py: place_category_links and place_suggestions have a FOREIGN KEY to
-- place_categories(category_key), so a library suggestion/link cannot be stored until this row exists (code-before-migration => HTTP 500).
-- Idempotent. Touches ONLY place_categories. Does not touch places, users, reviews or favorites.
-- Order of rollout: (1) back up, (2) run this migration (harmless for the old code), (3) deploy the code.
SET NAMES utf8mb4;
INSERT IGNORE INTO `place_categories` (`category_key`,`name_ar`,`name_en`,`show_on_landmark_map`,`sort_order`) VALUES
('libraries','المكتبات','Libraries',1,5);
UPDATE `place_categories` SET `name_ar`='المعالم التاريخية',`name_en`='Historical landmarks',`sort_order`=1 WHERE `category_key`='historical';
UPDATE `place_categories` SET `name_ar`='المساجد',`name_en`='Mosques',`sort_order`=2 WHERE `category_key`='mosques';
UPDATE `place_categories` SET `name_ar`='المتاحف',`name_en`='Museums',`sort_order`=3 WHERE `category_key`='museums_culture';
UPDATE `place_categories` SET `name_ar`='الأسواق والمحلات',`name_en`='Markets and shops',`sort_order`=4 WHERE `category_key`='markets';
UPDATE `place_categories` SET `name_ar`='المشاعر المقدسة',`name_en`='Holy sites',`sort_order`=6 WHERE `category_key`='sacred_sites';
