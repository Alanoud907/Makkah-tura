-- Rollback of 004 (DATA). Owner approval required. Back up first.
-- Deletes only the places inserted by 004 (marked in place_geo.source_ref). ON DELETE CASCADE also removes their
-- category links, relations, geo/research rows — and any favorites/reviews users added to them. Check first:
--   SELECT p.id, p.name FROM places p JOIN place_geo g ON g.place_id = p.id WHERE g.source_ref LIKE 'week11-004:%';
SET NAMES utf8mb4;
DELETE FROM `places` WHERE `id` IN (SELECT `place_id` FROM (SELECT DISTINCT `place_id` FROM `place_geo` WHERE `source_ref` LIKE 'week11-004:%') AS t);
