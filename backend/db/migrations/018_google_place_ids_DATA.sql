-- Migration 018 (DATA, DRAFT, NOT APPLIED): Google Place IDs for 19 records. Requires 013 (and 014 for the new ones).
-- Check positions before applying: Jabal Thawr differs by 754 m (a mountain). No rating is stored anywhere.
-- Not mapped: Muzdalifah, two shops and the Hira district shops record.
SET NAMES utf8mb4;
-- المسجد الحرام: 112 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJk7Q_TbcEwhURhUcJjk_50VU','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'المسجد الحرام' LIMIT 1;
-- غار حراء: 26 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJPwNL_DsDwhURqdUINYAb04U','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'غار حراء' LIMIT 1;
-- جبل النور: 299 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJC7NJKAgDwhURZU_wuW3mta4','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'جبل النور' LIMIT 1;
-- جبل ثور: 754 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJEULvngsFwhURNf7liuDCCKU','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'جبل ثور' LIMIT 1;
-- منى: 229 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJAzWFNg8EwhURtJe38kbLo9Y','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'منى' LIMIT 1;
-- مسجد الخيف: 44 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJsx7o2XIEwhURzyvKs9ZFxzc','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'مسجد الخيف' LIMIT 1;
-- مسجد المشعر الحرام: 4 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJ89pyBpEGwhUREyH9bgvjY1w','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'مسجد المشعر الحرام' LIMIT 1;
-- جبل عرفات (جبل الرحمة): 11 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJIxla5hr96RURsXDK1qQK-gA','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'جبل عرفات (جبل الرحمة)' LIMIT 1;
-- مسجد نمرة: 3 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJi9FI-psHwhURBxX6sks9GLo','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'مسجد نمرة' LIMIT 1;
-- مسجد التنعيم (مسجد عائشة): 5 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJEas6Wd0dwhURhHWjm8YqEN4','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'مسجد التنعيم (مسجد عائشة)' LIMIT 1;
-- مسجد الجن: 4 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJ1YFfUKYEwhURkc_OpjkJxQg','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'مسجد الجن' LIMIT 1;
-- معرض عمارة الحرمين الشريفين: 6 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJHXldu8AbwhURLiacbGgOg78','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'معرض عمارة الحرمين الشريفين' LIMIT 1;
-- مول جبل عمر (سوق الخليل): 8 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJB7Rt07UEwhUR_QAslBTpNco','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'مول جبل عمر (سوق الخليل)' LIMIT 1;
-- الحجاز مول (مول الحجاز): 7 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJlx9q6Q4bwhURFerTvQup53U','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'الحجاز مول (مول الحجاز)' LIMIT 1;
-- مول أبراج البيت (أبراج مكة): 165 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJ8_qhozgFwhURon8ib7rSgLE','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'مول أبراج البيت (أبراج مكة)' LIMIT 1;
-- تمور مكة – سوق الخليل: 222 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJP41cGAAFwhURoH-86nN2Oq8','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'تمور مكة – سوق الخليل' LIMIT 1;
-- مكتبة الحرم المكي الشريف (بطحاء قريش): 51 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJhUd1pxEPwhURcwrhRBdylgg','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'مكتبة الحرم المكي الشريف (بطحاء قريش)' LIMIT 1;
-- مكتبة المسجد الحرام: 20 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJE7O_AbcEwhUR-Bu5iWDBlfI','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'مكتبة المسجد الحرام' LIMIT 1;
-- مكتبة ابن باز العامة: 20 m
INSERT IGNORE INTO `place_external_ids` (`place_id`,`provider`,`external_id`,`verified_on`,`source_url`) SELECT `id`,'google_places','ChIJJbwYCIcEwhUR7MA5ldffuQY','2026-11-29','https://developers.google.com/maps/documentation/places/web-service/place-id' FROM `places` WHERE `name` = 'مكتبة ابن باز العامة' LIMIT 1;
