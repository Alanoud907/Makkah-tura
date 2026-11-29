-- Rollback of 017. Deletes only the places this migration inserted (marked in place_geo.source_ref).
-- ON DELETE CASCADE also removes favorites and reviews users added to them. Check first:
--   SELECT p.id, p.name FROM places p JOIN place_geo g ON g.place_id = p.id WHERE g.source_ref LIKE 'gaps-017:%';
SET NAMES utf8mb4;
DELETE FROM `places` WHERE `id` IN (SELECT `place_id` FROM (SELECT DISTINCT `place_id` FROM `place_geo` WHERE `source_ref` LIKE 'gaps-017:%') AS t);
