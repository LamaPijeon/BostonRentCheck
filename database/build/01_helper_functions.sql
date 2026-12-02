SELECT CONCAT(NOW(), '  Step 1 of 10: helper functions') AS progress;

-- =====================================================================
-- 1. Helper functions
-- =====================================================================

DROP FUNCTION IF EXISTS clean_street;
DROP FUNCTION IF EXISTS clean_zip;
DROP FUNCTION IF EXISTS to_number;
DROP FUNCTION IF EXISTS to_datetime;

DELIMITER $$

-- Makes street names look the same in every dataset.
-- Example: Lexington Street, LEXINGTON ST, and lexington st. all become LEXINGTON ST
CREATE FUNCTION clean_street(s TEXT) RETURNS VARCHAR(255) DETERMINISTIC NO SQL
BEGIN
  IF s IS NULL THEN RETURN NULL; END IF;
  SET s = UPPER(REPLACE(s, '&amp;', '&'));
  SET s = REGEXP_REPLACE(s, ' (#|APT |UNIT ).*$', '');  -- drop apartment numbers
  SET s = REGEXP_REPLACE(s, '[^A-Z0-9 ]', '');         -- drop punctuation
  SET s = TRIM(REGEXP_REPLACE(s, ' +', ' '));          -- collapse extra spaces
  SET s = CONCAT(' ', s, ' ');
  SET s = REPLACE(s, ' STREET ', ' ST ');
  SET s = REPLACE(s, ' AVENUE ', ' AVE ');
  SET s = REPLACE(s, ' AV ', ' AVE ');
  SET s = REPLACE(s, ' ROAD ', ' RD ');
  SET s = REPLACE(s, ' PLACE ', ' PL ');
  SET s = REPLACE(s, ' SAINT ', ' ST ');
  RETURN NULLIF(TRIM(s), '');
END$$

-- First 4 or 5 digit number, padded to 5 digits. Example: 2116 becomes 02116
CREATE FUNCTION clean_zip(s TEXT) RETURNS CHAR(5) DETERMINISTIC NO SQL
BEGIN
  RETURN LPAD(REGEXP_SUBSTR(s, '[0-9]{4,5}'), 5, '0');
END$$

-- Keeps only digits, dots, and minus signs. Example: $36,500.00 becomes 36500
CREATE FUNCTION to_number(s TEXT) RETURNS DOUBLE DETERMINISTIC NO SQL
BEGIN
  RETURN NULLIF(REGEXP_REPLACE(s, '[^0-9.-]', ''), '') + 0;
END$$

-- Text like 2021-01-01 08:44:00.123+00 to a DATETIME (keeps the first 19 characters).
-- Note: wrapping the text in NULLIF before the CAST does not work, MySQL gives NULL for every date.
CREATE FUNCTION to_datetime(s TEXT) RETURNS DATETIME DETERMINISTIC NO SQL
BEGIN
  IF s IS NULL OR TRIM(s) = '' THEN RETURN NULL; END IF;
  RETURN CAST(LEFT(TRIM(s), 19) AS DATETIME);
END$$

DELIMITER ;
