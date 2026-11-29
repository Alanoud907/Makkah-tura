-- Migration 017 (DATA, OPTIONAL, NOT APPLIED): Makkah Al-Mukarramah Library.
-- PARTIALLY VERIFIED: existence from a 2017 newspaper article and OpenStreetMap; current opening status and an
-- official source were not found. The site is religiously sensitive: needs a qualified reviewer before applying.
SET NAMES utf8mb4;
-- makkah-library
INSERT INTO `places` (`name`,`name_en`,`description`,`description_en`,`image`,`category`,`latitude`,`longitude`,`address`,`address_en`,`district`,`district_en`,`city`,`city_en`,`recognition_enabled`)
SELECT 'مكتبة مكة المكرمة','Makkah Al-Mukarramah Library','مكتبة عامة شرق المسجد الحرام.','A public library east of the Grand Mosque.','','مكتبات',21.4249279,39.8299404,'شرق المسجد الحرام','East of the Grand Mosque',NULL,NULL,'مكة المكرمة','Makkah',0 FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM `places` WHERE `name` = 'مكتبة مكة المكرمة');
INSERT IGNORE INTO `place_category_links` (`place_id`,`category_key`,`is_primary`) SELECT p.`id`,'libraries',1 FROM `places` p WHERE p.`id` = (SELECT `id` FROM `places` WHERE `name` = 'مكتبة مكة المكرمة' AND `description` = 'مكتبة عامة شرق المسجد الحرام.' LIMIT 1);
INSERT IGNORE INTO `place_geo` (`place_id`,`source_name`,`source_url`,`source_ref`,`latitude`,`longitude`,`confirmed`,`is_display`,`checked_on`,`notes`) SELECT p.`id`,'OpenStreetMap','https://www.openstreetmap.org/way/187609532','gaps-017:makkah-library',21.4249279,39.8299404,0,1,'2026-11-29','© OpenStreetMap contributors (ODbL).' FROM `places` p WHERE p.`id` = (SELECT `id` FROM `places` WHERE `name` = 'مكتبة مكة المكرمة' AND `description` = 'مكتبة عامة شرق المسجد الحرام.' LIMIT 1);
INSERT IGNORE INTO `place_research` (`place_id`,`source_name`,`source_url`,`checked_on`) SELECT p.`id`,'صحيفة الاقتصادية (22-09-2017)','https://www.aleqt.com/2017/09/22/article_1255506.html','2026-11-29' FROM `places` p WHERE p.`id` = (SELECT `id` FROM `places` WHERE `name` = 'مكتبة مكة المكرمة' AND `description` = 'مكتبة عامة شرق المسجد الحرام.' LIMIT 1);
