-- =====================================================================
-- BostonRentCheck: build the clean tables from the raw ones
--
-- Run from Terminal in the project folder, after load_raw_data.sql:
--   mysql --unbuffered -u root -p boston_rent < database/build_clean_tables.sql
--
-- It prints a progress line with the time at the start of each step.
-- Safe to rerun. It drops and rebuilds everything except the raw_ tables.
-- =====================================================================

USE boston_rent;

-- Use the same text collation as the tables, so text comparisons always work
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;

-- Relaxed mode: a bad value (like an unreadable date) becomes NULL
-- instead of stopping the whole script
SET SESSION sql_mode = '';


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


SELECT CONCAT(NOW(), '  Step 2 of 10: creating tables') AS progress;

-- =====================================================================
-- 2. Create the tables
-- =====================================================================

DROP VIEW IF EXISTS v_owner_portfolio;

-- violation_case is made by normalize_3nf.sql, but it has to be dropped
-- here too, or a rebuild keeps the old cases
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS building_flag, permit, service_request, violation_case, violation,
                     complaint_category, address, parcel, owner, owner_group;
SET FOREIGN_KEY_CHECKS = 1;

-- Owners who share a tax mailing address (one landlord, many LLCs)
CREATE TABLE owner_group (
  owner_group_id INT AUTO_INCREMENT PRIMARY KEY,
  mailing_key    VARCHAR(255) UNIQUE
);

CREATE TABLE owner (
  owner_id       INT AUTO_INCREMENT PRIMARY KEY,
  owner_group_id INT,
  owner_name     VARCHAR(255),
  mailing_key    VARCHAR(255),
  UNIQUE (owner_name, mailing_key),
  FOREIGN KEY (owner_group_id) REFERENCES owner_group (owner_group_id)
);

CREATE TABLE parcel (
  pid          VARCHAR(20) PRIMARY KEY,
  owner_id     INT,
  address_text VARCHAR(255),
  zip          CHAR(5),
  land_use     VARCHAR(100),
  year_built   INT,
  total_value  DOUBLE,
  FOREIGN KEY (owner_id) REFERENCES owner (owner_id)
);

-- Every official city address. The other tables connect through this one.
CREATE TABLE address (
  sam_address_id INT PRIMARY KEY,
  pid            VARCHAR(20),
  full_address   VARCHAR(255),
  street         VARCHAR(255),
  num_from       INT,
  num_to         INT,
  unit           VARCHAR(50),
  zip            CHAR(5),
  lat            DOUBLE,
  lon            DOUBLE,
  INDEX (street, zip),
  FOREIGN KEY (pid) REFERENCES parcel (pid)
);

-- Sorts the 311 complaint types into a few categories
CREATE TABLE complaint_category (
  type     VARCHAR(255) PRIMARY KEY,
  category VARCHAR(30)
);

CREATE TABLE violation (
  violation_id   INT AUTO_INCREMENT PRIMARY KEY,
  case_no        VARCHAR(50),
  status         VARCHAR(50),
  status_date    DATETIME,
  description    TEXT,
  sam_address_id INT,
  pid            VARCHAR(20),
  FOREIGN KEY (sam_address_id) REFERENCES address (sam_address_id),
  FOREIGN KEY (pid) REFERENCES parcel (pid)
);

CREATE TABLE service_request (
  case_id        VARCHAR(30) PRIMARY KEY,
  type           VARCHAR(255),
  status         VARCHAR(30),
  opened         DATETIME,
  closed         DATETIME,
  address_text   VARCHAR(255),
  house_number   INT,
  street         VARCHAR(255),
  zip            CHAR(5),
  lat            DOUBLE,
  lon            DOUBLE,
  sam_address_id INT,
  INDEX (street, zip),
  FOREIGN KEY (type) REFERENCES complaint_category (type),
  FOREIGN KEY (sam_address_id) REFERENCES address (sam_address_id)
);

CREATE TABLE permit (
  permit_id     INT AUTO_INCREMENT PRIMARY KEY,
  permit_number VARCHAR(50),
  pid           VARCHAR(20),
  work_type     VARCHAR(255),
  description   TEXT,
  valuation     DOUBLE,
  issued_date   DATETIME,
  status        VARCHAR(50),
  FOREIGN KEY (pid) REFERENCES parcel (pid)
);

-- Warnings about chronic problems at a property
CREATE TABLE building_flag (
  flag_id     INT AUTO_INCREMENT PRIMARY KEY,
  pid         VARCHAR(20),
  flag_type   VARCHAR(50),
  occurrences INT,
  last_seen   DATE,
  FOREIGN KEY (pid) REFERENCES parcel (pid)
);


SELECT CONCAT(NOW(), '  Step 3 of 10: owners and parcels') AS progress;

-- =====================================================================
-- 3. Owners and parcels (from property assessment)
-- The mailing key is the cleaned mailing address plus ZIP.
-- =====================================================================

INSERT IGNORE INTO owner (owner_name, mailing_key)
SELECT DISTINCT
  UPPER(TRIM(owner)),
  CONCAT_WS(' ', clean_street(mail_street_address), clean_zip(mail_zip_code))
FROM raw_property_assessment;

INSERT INTO owner_group (mailing_key)
SELECT DISTINCT mailing_key FROM owner WHERE mailing_key <> '';

UPDATE owner o
JOIN owner_group g ON g.mailing_key = o.mailing_key
SET o.owner_group_id = g.owner_group_id;

INSERT IGNORE INTO parcel (pid, owner_id, address_text, zip, land_use, year_built, total_value)
SELECT
  r.pid,
  o.owner_id,
  TRIM(CONCAT_WS(' ', r.st_num, r.st_name, NULLIF(r.unit_num, ''))),
  clean_zip(r.zip_code),
  r.lu_desc,
  NULLIF(r.yr_built, ''),
  to_number(r.total_value)
FROM raw_property_assessment r
LEFT JOIN owner o
  ON o.owner_name = UPPER(TRIM(r.owner))
 AND o.mailing_key = CONCAT_WS(' ', clean_street(r.mail_street_address), clean_zip(r.mail_zip_code));


SELECT CONCAT(NOW(), '  Step 4 of 10: addresses') AS progress;

-- =====================================================================
-- 4. Addresses (from SAM), linked to parcels by parcel ID
-- num_from and num_to hold a range, so 6-10 A St covers 6 through 10
-- =====================================================================

INSERT IGNORE INTO address (sam_address_id, pid, full_address, street, num_from, num_to, unit, zip, lat, lon)
SELECT
  s.sam_address_id,
  p.pid,
  s.full_address,
  clean_street(s.full_street_name),
  NULLIF(s.street_number_sort, ''),
  COALESCE(NULLIF(s.range_to, ''), NULLIF(s.street_number_sort, '')),
  NULLIF(s.unit, ''),
  clean_zip(s.zip_code),
  to_number(s.point_y),
  to_number(s.point_x)
FROM raw_sam_addresses s
LEFT JOIN parcel p ON p.pid = s.parcel_id;


SELECT CONCAT(NOW(), '  Step 5 of 10: complaint categories') AS progress;

-- =====================================================================
-- 5. Complaint categories (sorted by keywords in the 311 type)
-- =====================================================================

INSERT IGNORE INTO complaint_category (type, category)
SELECT DISTINCT
  COALESCE(NULLIF(type, ''), 'Unknown'),
  CASE
    WHEN type LIKE '%heat%' THEN 'heat'
    WHEN type LIKE '%rodent%' OR type LIKE '%pest%' OR type LIKE '%bed bug%'
      OR type LIKE '%mice%' OR type LIKE '%roach%' THEN 'pests'
    WHEN type LIKE '%leak%' OR type LIKE '%plumbing%' OR type LIKE '%water%' THEN 'water'
    WHEN type LIKE '%trash%' OR type LIKE '%garbage%' OR type LIKE '%dumpster%'
      OR type LIKE '%recycl%' THEN 'trash'
    WHEN type LIKE '%living condition%' OR type LIKE '%poor condition%'
      OR type LIKE '%unsanitary%' THEN 'housing'
    WHEN type LIKE '%noise%' THEN 'noise'
    ELSE 'other'
  END
FROM raw_311;


SELECT CONCAT(NOW(), '  Step 6 of 10: violations') AS progress;

-- =====================================================================
-- 6. Violations: the city already gives each one a SAM address ID
-- =====================================================================

INSERT INTO violation (case_no, status, status_date, description, sam_address_id, pid)
SELECT
  v.case_no,
  v.status,
  to_datetime(v.status_dttm),
  v.description,
  a.sam_address_id,
  a.pid
FROM raw_violations v
LEFT JOIN address a ON a.sam_address_id = v.sam_id;


SELECT CONCAT(NOW(), '  Step 7 of 10: permits') AS progress;

-- =====================================================================
-- 7. Permits: the city already gives each one a parcel ID
-- =====================================================================

INSERT INTO permit (permit_number, pid, work_type, description, valuation, issued_date, status)
SELECT
  r.permitnumber,
  p.pid,
  r.permittypedescr,
  r.description,
  to_number(r.declared_valuation),
  to_datetime(r.issued_date),
  r.status
FROM raw_permits r
LEFT JOIN parcel p ON p.pid = r.parcel_id;


SELECT CONCAT(NOW(), '  Step 8 of 10: loading 311 (slow, about 1.6 million rows)') AS progress;

-- =====================================================================
-- 8. 311 requests: no address ID, so we match by street, ZIP, and number
-- This is the slow part (about 1.6 million rows).
-- =====================================================================

INSERT IGNORE INTO service_request (case_id, type, status, opened, closed, address_text,
                                    house_number, street, zip, lat, lon)
SELECT
  case_enquiry_id,
  COALESCE(NULLIF(type, ''), 'Unknown'),
  case_status,
  to_datetime(open_dt),
  to_datetime(closed_dt),
  REPLACE(location, '&amp;', '&'),
  REGEXP_SUBSTR(location_street_name, '^[0-9]+'),
  -- remove the house number (like 115 or 1295-1297) before cleaning the street
  clean_street(REGEXP_REPLACE(location_street_name, '^[0-9]+[A-Z]?(-[0-9]+[A-Z]?)? ', '')),
  -- older years leave the ZIP column blank, so fall back to the end of the location text
  COALESCE(clean_zip(location_zipcode), clean_zip(REGEXP_SUBSTR(TRIM(location), '[0-9]{5}$'))),
  to_number(latitude),
  to_number(longitude)
FROM raw_311;

SELECT CONCAT(NOW(), '  Step 9 of 10: matching 311 to addresses (slow)') AS progress;

UPDATE service_request sr
JOIN address a
  ON a.street = sr.street
 AND a.zip = sr.zip
 AND sr.house_number BETWEEN a.num_from AND a.num_to
SET sr.sam_address_id = a.sam_address_id
WHERE a.unit IS NULL;


SELECT CONCAT(NOW(), '  Step 10 of 10: flags, landlord view, and report') AS progress;

-- =====================================================================
-- 9. Building flags
-- =====================================================================

-- 3 or more heat, pest, or water complaints in the last 2 years
INSERT INTO building_flag (pid, flag_type, occurrences, last_seen)
SELECT a.pid, CONCAT('repeat_', c.category), COUNT(*), DATE(MAX(sr.opened))
FROM service_request sr
JOIN address a ON a.sam_address_id = sr.sam_address_id
JOIN complaint_category c ON c.type = sr.type
WHERE c.category IN ('heat', 'pests', 'water')
  AND a.pid IS NOT NULL
  AND sr.opened >= NOW() - INTERVAL 2 YEAR
GROUP BY a.pid, c.category
HAVING COUNT(*) >= 3;

-- Any open code violation
INSERT INTO building_flag (pid, flag_type, occurrences, last_seen)
SELECT pid, 'open_violations', COUNT(*), DATE(MAX(status_date))
FROM violation
WHERE status = 'Open' AND pid IS NOT NULL
GROUP BY pid;


-- =====================================================================
-- 10. Landlord view: each owner group with its properties and problems
-- =====================================================================

CREATE VIEW v_owner_portfolio AS
SELECT
  g.owner_group_id,
  g.mailing_key,
  MIN(o.owner_name)              AS example_owner,
  COUNT(DISTINCT o.owner_id)     AS owner_names,
  COUNT(DISTINCT p.pid)          AS parcels,
  COUNT(DISTINCT v.violation_id) AS violations,
  COUNT(DISTINCT f.pid)          AS flagged_parcels
FROM owner_group g
JOIN owner o              ON o.owner_group_id = g.owner_group_id
JOIN parcel p             ON p.owner_id = o.owner_id
LEFT JOIN violation v     ON v.pid = p.pid
LEFT JOIN building_flag f ON f.pid = p.pid
GROUP BY g.owner_group_id, g.mailing_key;


-- =====================================================================
-- 11. Quick report
-- =====================================================================

SELECT 'violations matched to an address' AS result,
       ROUND(100 * AVG(sam_address_id IS NOT NULL), 1) AS pct FROM violation
UNION ALL
SELECT 'permits matched to a parcel', ROUND(100 * AVG(pid IS NOT NULL), 1) FROM permit
UNION ALL
SELECT '311 matched to an address', ROUND(100 * AVG(sam_address_id IS NOT NULL), 1) FROM service_request;

SELECT CONCAT(NOW(), '  Done') AS progress;
