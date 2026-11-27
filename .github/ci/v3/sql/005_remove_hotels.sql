-- CI test copy of local migration 005_remove_hotels (statements only, comments left out). It is loaded into the throw-away
-- test database to reproduce the catalogue the tests expect. This branch applies it nowhere else.
SET NAMES utf8mb4;
DELETE FROM `place_reviews` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` BETWEEN 1 AND 5 AND `category` = 'فنادق');
DELETE FROM `favorites` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` BETWEEN 1 AND 5 AND `category` = 'فنادق');
DELETE FROM `place_category_links` WHERE `place_id` IN (SELECT `id` FROM `places` WHERE `id` BETWEEN 1 AND 5 AND `category` = 'فنادق');
DELETE FROM `places` WHERE `id` BETWEEN 1 AND 5 AND `category` = 'فنادق'
  AND `name` IN ('موفنبيك برج هاجر مكة','زمزم بولمان مكة','فندق ساعة مكة فيرمونت','سويس أوتيل المقام مكة','رافلز مكة بالاس');
DELETE FROM `place_categories` WHERE `category_key` = 'hotels'
  AND NOT EXISTS (SELECT 1 FROM `place_category_links` l WHERE l.`category_key` = 'hotels')
  AND NOT EXISTS (SELECT 1 FROM `place_suggestions` s WHERE s.`category_key` = 'hotels');
