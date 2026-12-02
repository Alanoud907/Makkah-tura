-- Rollback of migration 012: removes `libraries` only if nothing references it and restores the 003 names/order.
SET NAMES utf8mb4;
DELETE FROM `place_categories` WHERE `category_key`='libraries'
  AND NOT EXISTS (SELECT 1 FROM `place_category_links` WHERE `category_key`='libraries')
  AND NOT EXISTS (SELECT 1 FROM `place_suggestions` WHERE `category_key`='libraries');
UPDATE `place_categories` SET `name_ar`='معالم تاريخية',`name_en`='Historical landmarks',`sort_order`=1 WHERE `category_key`='historical';
UPDATE `place_categories` SET `name_ar`='مساجد',`name_en`='Mosques',`sort_order`=2 WHERE `category_key`='mosques';
UPDATE `place_categories` SET `name_ar`='متاحف ومراكز ثقافية',`name_en`='Museums & cultural centres',`sort_order`=3 WHERE `category_key`='museums_culture';
UPDATE `place_categories` SET `name_ar`='أسواق',`name_en`='Markets',`sort_order`=4 WHERE `category_key`='markets';
UPDATE `place_categories` SET `name_ar`='مشاعر مقدسة',`name_en`='Holy sites',`sort_order`=5 WHERE `category_key`='sacred_sites';
