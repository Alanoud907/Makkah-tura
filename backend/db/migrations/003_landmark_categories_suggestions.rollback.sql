-- Rollback of migration 003. Owner approval required. Back up first.
-- Removes the new tables and the recognition_enabled column. Places created from approved
-- suggestions are NOT deleted here (they are ordinary `places` rows); review them before rolling back:
--   SELECT approved_place_id FROM place_suggestions WHERE status = 'approved';
SET NAMES utf8mb4;
DROP TABLE IF EXISTS `place_suggestion_images`;
DROP TABLE IF EXISTS `place_suggestions`;
DROP TABLE IF EXISTS `place_relations`;
DROP TABLE IF EXISTS `place_category_links`;
DROP TABLE IF EXISTS `place_categories`;
ALTER TABLE `places` DROP COLUMN IF EXISTS `recognition_enabled`;
