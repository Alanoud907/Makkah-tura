-- CI test copy of local migration 008_remove_hira_quran_museum (statements only, comments left out). It is loaded into the throw-away
-- test database to reproduce the catalogue the tests expect. This branch applies it nowhere else.
SET NAMES utf8mb4;
DELETE FROM `place_reviews` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` IN (18, 19) AND `name` IN ('حي حراء الثقافي', 'متحف القرآن الكريم'));
DELETE FROM `favorites` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` IN (18, 19) AND `name` IN ('حي حراء الثقافي', 'متحف القرآن الكريم'));
DELETE FROM `place_images` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` IN (18, 19) AND `name` IN ('حي حراء الثقافي', 'متحف القرآن الكريم'));
DELETE FROM `place_people` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` IN (18, 19) AND `name` IN ('حي حراء الثقافي', 'متحف القرآن الكريم'));
DELETE FROM `place_research` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` IN (18, 19) AND `name` IN ('حي حراء الثقافي', 'متحف القرآن الكريم'));
DELETE FROM `place_geo` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` IN (18, 19) AND `name` IN ('حي حراء الثقافي', 'متحف القرآن الكريم'));
DELETE FROM `place_category_links` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` IN (18, 19) AND `name` IN ('حي حراء الثقافي', 'متحف القرآن الكريم'));
DELETE FROM `place_relations` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` IN (18, 19) AND `name` IN ('حي حراء الثقافي', 'متحف القرآن الكريم'))
   OR `related_place_id` IN (SELECT `id` FROM `places` WHERE `id` IN (18, 19) AND `name` IN ('حي حراء الثقافي', 'متحف القرآن الكريم'));
DELETE FROM `places` WHERE `id` IN (18, 19) AND `name` IN ('حي حراء الثقافي', 'متحف القرآن الكريم');
