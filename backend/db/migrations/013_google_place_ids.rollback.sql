-- Rollback of 013. The table holds only Place IDs; dropping it disables the rating card ("unavailable").
SET NAMES utf8mb4;
DROP TABLE IF EXISTS `place_external_ids`;
