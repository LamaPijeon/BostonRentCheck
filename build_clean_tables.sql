-- =====================================================================
-- BostonRentCheck: build the clean, connected tables
--
-- Run AFTER load_raw_data.sql. Reads the raw_ staging tables and builds:
--   owner_group, owner, parcel, address, complaint_category,
--   violation, service_request, permit, building_flag
-- plus the view v_owner_portfolio.
--
-- Safe to rerun from the top. It drops and rebuilds everything except
-- the raw_ tables. Takes a while because of the 311 data.
--
-- Run it from Terminal, not Workbench (see README):
--   mysql -u root -p boston_rent < build_clean_tables.sql
-- Workbench stops any statement after 30 seconds by default, and the
-- 311 steps take longer than that.
-- =====================================================================

USE boston_rent;

-- Make text typed in this script use the same collation as the tables
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;

-- Workbench blocks UPDATEs without a key in the WHERE clause by default
SET SQL_SAFE_UPDATES = 0;


-- =====================================================================
-- 1. HELPER FUNCTIONS
-- Same cleaning rules for every dataset, so values line up across tables.
-- The backend can call these too, to clean what a user types in search.
-- =====================================================================

DROP FUNCTION IF EXISTS clean_text;
DROP FUNCTION IF EXISTS norm_street;
DROP FUNCTION IF EXISTS norm_street_from_line;
DROP FUNCTION IF EXISTS norm_owner;
DROP FUNCTION IF EXISTS norm_number;
DROP FUNCTION IF EXISTS norm_zip;
DROP FUNCTION IF EXISTS to_decimal;
DROP FUNCTION IF EXISTS to_double;
DROP FUNCTION IF EXISTS to_datetime;
DROP PROCEDURE IF EXISTS load_311_year;

DELIMITER $$

-- Uppercase, fix the HTML ampersand, drop punctuation, collapse spaces
CREATE FUNCTION clean_text(s TEXT) RETURNS VARCHAR(255)
DETERMINISTIC NO SQL
BEGIN
  IF s IS NULL THEN RETURN NULL; END IF;
  SET s = UPPER(s);
  SET s = REPLACE(s, '&AMP;', '&');
  SET s = REGEXP_REPLACE(s, '[^A-Z0-9& ]', ' ');
  SET s = TRIM(REGEXP_REPLACE(s, ' +', ' '));
  IF s = '' THEN RETURN NULL; END IF;
  RETURN LEFT(s, 255);
END$$

-- Street names: LEXINGTON STREET, Lexington St, LEXINGTON ST all become LEXINGTON ST
CREATE FUNCTION norm_street(s TEXT) RETURNS VARCHAR(255)
DETERMINISTIC NO SQL
BEGIN
  SET s = clean_text(s);
  IF s IS NULL THEN RETURN NULL; END IF;
  SET s = CONCAT(' ', s, ' ');
  SET s = REPLACE(s, ' SAINT ', ' ST ');
  SET s = REPLACE(s, ' STREET ', ' ST ');
  SET s = REPLACE(s, ' AVENUE ', ' AVE ');
  SET s = REPLACE(s, ' AV ', ' AVE ');
  SET s = REPLACE(s, ' ROAD ', ' RD ');
  SET s = REPLACE(s, ' PLACE ', ' PL ');
  SET s = REPLACE(s, ' BOULEVARD ', ' BLVD ');
  SET s = REPLACE(s, ' DRIVE ', ' DR ');
  SET s = REPLACE(s, ' COURT ', ' CT ');
  SET s = REPLACE(s, ' SQUARE ', ' SQ ');
  SET s = REPLACE(s, ' TERRACE ', ' TER ');
  SET s = REPLACE(s, ' PARKWAY ', ' PKWY ');
  SET s = REPLACE(s, ' HIGHWAY ', ' HWY ');
  SET s = REPLACE(s, ' LANE ', ' LN ');
  SET s = REPLACE(s, ' CIRCLE ', ' CIR ');
  SET s = REPLACE(s, ' WHARF ', ' WHF ');
  RETURN LEFT(TRIM(s), 255);
END$$

-- Full street lines like 181-183 State ST or 115 Jersey St #3
-- Strips the house number and unit, then normalizes the street
CREATE FUNCTION norm_street_from_line(s TEXT) RETURNS VARCHAR(255)
DETERMINISTIC NO SQL
BEGIN
  IF s IS NULL THEN RETURN NULL; END IF;
  SET s = REPLACE(UPPER(s), '&AMP;', '&');
  SET s = REGEXP_REPLACE(s, '^ *[0-9]+[A-Z]?( *- *[0-9]+[A-Z]?)? +', '');
  SET s = REGEXP_REPLACE(s, ' *(#|APT |UNIT |STE |SUITE ).*$', '');
  RETURN norm_street(s);
END$$

-- Owner names: A.B.C. L.L.C. and ABC LLC both become ABC LLC
CREATE FUNCTION norm_owner(s TEXT) RETURNS VARCHAR(255)
DETERMINISTIC NO SQL
BEGIN
  IF s IS NULL THEN RETURN NULL; END IF;
  SET s = REPLACE(UPPER(s), '.', '');
  SET s = clean_text(s);
  IF s IS NULL THEN RETURN NULL; END IF;
  SET s = CONCAT(' ', s, ' ');
  SET s = REPLACE(s, ' L L C ', ' LLC ');
  SET s = REPLACE(s, ' LIMITED LIABILITY COMPANY ', ' LLC ');
  SET s = REPLACE(s, ' INCORPORATED ', ' INC ');
  SET s = REPLACE(s, ' CORPORATION ', ' CORP ');
  SET s = REPLACE(s, ' COMPANY ', ' CO ');
  SET s = REPLACE(s, ' LIMITED PARTNERSHIP ', ' LP ');
  SET s = REPLACE(s, ' TRUSTEES ', ' TR ');
  SET s = REPLACE(s, ' TRUSTEE ', ' TR ');
  SET s = REPLACE(s, ' TRSTS ', ' TR ');
  SET s = REPLACE(s, ' TRST ', ' TR ');
  SET s = REPLACE(s, ' TRS ', ' TR ');
  RETURN LEFT(TRIM(s), 255);
END$$

-- Leading whole number: 6-10 gives 6, 12A gives 12, blank gives NULL
CREATE FUNCTION norm_number(s TEXT) RETURNS INT
DETERMINISTIC NO SQL
BEGIN
  DECLARE d VARCHAR(50);
  SET d = REGEXP_SUBSTR(TRIM(s), '^[0-9]+');
  IF d IS NULL OR LENGTH(d) > 9 THEN RETURN NULL; END IF;
  RETURN CAST(d AS UNSIGNED);
END$$

-- 5 digit ZIP, putting back a lost leading zero (2116 becomes 02116)
CREATE FUNCTION norm_zip(s TEXT) RETURNS CHAR(5)
DETERMINISTIC NO SQL
BEGIN
  DECLARE d VARCHAR(10);
  SET s = TRIM(s);
  IF s IS NULL OR s = '' THEN RETURN NULL; END IF;
  SET d = REGEXP_SUBSTR(s, '[0-9]{5}');
  IF d IS NOT NULL THEN RETURN d; END IF;
  IF s REGEXP '^[0-9]{3,4}$' THEN RETURN LPAD(s, 5, '0'); END IF;
  RETURN NULL;
END$$

-- Money and numbers: $36,500.00 becomes 36500.00
CREATE FUNCTION to_decimal(s TEXT) RETURNS DECIMAL(15,2)
DETERMINISTIC NO SQL
BEGIN
  SET s = REGEXP_REPLACE(TRIM(s), '[^0-9.-]', '');
  IF s REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN
    RETURN CAST(s AS DECIMAL(15,2));
  END IF;
  RETURN NULL;
END$$

-- Latitude and longitude
CREATE FUNCTION to_double(s TEXT) RETURNS DOUBLE
DETERMINISTIC NO SQL
BEGIN
  SET s = TRIM(s);
  IF s REGEXP '^-?[0-9]+([.][0-9]+)?$' THEN RETURN s + 0; END IF;
  RETURN NULL;
END$$

-- Dates: handles 2021-01-12 08:08:52.82, 2021-01-28 16:29:26+00, and 9/25/2009
CREATE FUNCTION to_datetime(s TEXT) RETURNS DATETIME
DETERMINISTIC NO SQL
BEGIN
  SET s = TRIM(s);
  IF s IS NULL OR s = '' THEN RETURN NULL; END IF;
  IF s REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}' THEN
    RETURN CAST(LEFT(s, 19) AS DATETIME);
  END IF;
  IF s REGEXP '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}' THEN
    RETURN STR_TO_DATE(SUBSTRING_INDEX(s, ' ', 1), '%m/%d/%Y');
  END IF;
  RETURN NULL;
END$$

DELIMITER ;


-- =====================================================================
-- 2. CREATE THE CLEAN TABLES
-- =====================================================================

DROP VIEW IF EXISTS v_owner_portfolio;

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS building_flag;
DROP TABLE IF EXISTS permit;
DROP TABLE IF EXISTS service_request;
DROP TABLE IF EXISTS violation;
DROP TABLE IF EXISTS complaint_category;
DROP TABLE IF EXISTS address;
DROP TABLE IF EXISTS parcel;
DROP TABLE IF EXISTS owner;
DROP TABLE IF EXISTS owner_group;
DROP TABLE IF EXISTS stg_assessment;
DROP TABLE IF EXISTS tmp_match_int;
DROP TABLE IF EXISTS tmp_match_text;
SET FOREIGN_KEY_CHECKS = 1;

-- All owners that share one tax mailing address (catches landlords with many LLCs)
CREATE TABLE owner_group (
  owner_group_id  INT AUTO_INCREMENT PRIMARY KEY,
  mailing_key     VARCHAR(255) NOT NULL,
  display_name    VARCHAR(255),
  UNIQUE KEY uq_owner_group_mailing (mailing_key)
);

CREATE TABLE owner (
  owner_id          INT AUTO_INCREMENT PRIMARY KEY,
  owner_group_id    INT NOT NULL,
  owner_name        VARCHAR(255),
  owner_name_clean  VARCHAR(255) NOT NULL,
  mailing_key       VARCHAR(255) NOT NULL,
  mailing_address   VARCHAR(255),
  mailing_city      VARCHAR(100),
  mailing_state     VARCHAR(20),
  mailing_zip       CHAR(5),
  UNIQUE KEY uq_owner (owner_name_clean, mailing_key),
  FULLTEXT KEY ft_owner_name (owner_name_clean),
  CONSTRAINT fk_owner_group FOREIGN KEY (owner_group_id)
    REFERENCES owner_group (owner_group_id)
);

CREATE TABLE parcel (
  pid                 VARCHAR(20) PRIMARY KEY,
  owner_id            INT,
  cm_id               VARCHAR(20),
  street_number       INT,
  street_number_text  VARCHAR(20),
  street_name         VARCHAR(255),
  unit                VARCHAR(50),
  city                VARCHAR(100),
  zip                 CHAR(5),
  land_use_code       VARCHAR(10),
  land_use            VARCHAR(100),
  building_type       VARCHAR(100),
  owner_occupied      BOOLEAN,
  res_units           INT,
  year_built          INT,
  total_value         DECIMAL(15,2),
  fiscal_year         SMALLINT,
  INDEX idx_parcel_street (street_name, zip),
  INDEX idx_parcel_cm (cm_id),
  CONSTRAINT fk_parcel_owner FOREIGN KEY (owner_id) REFERENCES owner (owner_id)
);

-- One row per official city address (SAM). The hub everything attaches to.
CREATE TABLE address (
  sam_address_id  INT PRIMARY KEY,
  building_id     INT,
  pid             VARCHAR(20),
  parcel_id_raw   VARCHAR(20),
  full_address    VARCHAR(255),
  num_from        INT,
  num_to          INT,
  street_name     VARCHAR(255),
  unit            VARCHAR(50),
  neighborhood    VARCHAR(100),
  zip             CHAR(5),
  lat             DOUBLE,
  lon             DOUBLE,
  INDEX idx_address_match (street_name, zip, num_from, num_to),
  INDEX idx_address_pid (pid),
  INDEX idx_address_building (building_id),
  INDEX idx_address_coords (lat, lon),
  CONSTRAINT fk_address_parcel FOREIGN KEY (pid) REFERENCES parcel (pid)
);

-- Hand-made lookup: groups the many 311 types into categories we care about
CREATE TABLE complaint_category (
  type              VARCHAR(255) PRIMARY KEY,
  category          VARCHAR(30) NOT NULL,
  is_health_safety  BOOLEAN NOT NULL
);

CREATE TABLE violation (
  violation_id    INT AUTO_INCREMENT PRIMARY KEY,
  case_no         VARCHAR(50),
  status          VARCHAR(50),
  status_date     DATETIME,
  code            VARCHAR(50),
  description     TEXT,
  address_text    VARCHAR(255),
  street_number   INT,
  street_name     VARCHAR(255),
  zip             CHAR(5),
  lat             DOUBLE,
  lon             DOUBLE,
  sam_id_raw      INT,
  sam_address_id  INT,
  pid             VARCHAR(20),
  match_method    VARCHAR(20) NOT NULL DEFAULT 'unmatched',
  INDEX idx_violation_case (case_no),
  INDEX idx_violation_sam (sam_address_id),
  INDEX idx_violation_pid (pid),
  INDEX idx_violation_street (street_name, zip),
  CONSTRAINT fk_violation_address FOREIGN KEY (sam_address_id) REFERENCES address (sam_address_id),
  CONSTRAINT fk_violation_parcel FOREIGN KEY (pid) REFERENCES parcel (pid)
);

CREATE TABLE service_request (
  case_id         VARCHAR(30) PRIMARY KEY,
  type            VARCHAR(255) NOT NULL,
  reason          VARCHAR(255),
  department      VARCHAR(100),
  status          VARCHAR(30),
  opened          DATETIME,
  closed          DATETIME,
  address_text    VARCHAR(255),
  street_number   INT,
  street_name     VARCHAR(255),
  zip             CHAR(5),
  neighborhood    VARCHAR(255),
  lat             DOUBLE,
  lon             DOUBLE,
  source_year     SMALLINT,
  sam_address_id  INT,
  match_method    VARCHAR(20) NOT NULL DEFAULT 'unmatched',
  INDEX idx_sr_type (type),
  INDEX idx_sr_opened (opened),
  INDEX idx_sr_sam (sam_address_id),
  INDEX idx_sr_coords (lat, lon),
  INDEX idx_sr_street (street_name, zip),
  CONSTRAINT fk_sr_category FOREIGN KEY (type) REFERENCES complaint_category (type),
  CONSTRAINT fk_sr_address FOREIGN KEY (sam_address_id) REFERENCES address (sam_address_id)
);

CREATE TABLE permit (
  permit_id        INT AUTO_INCREMENT PRIMARY KEY,
  permit_number    VARCHAR(50),
  work_type        VARCHAR(50),
  permit_type      VARCHAR(255),
  description      TEXT,
  applicant        VARCHAR(255),
  valuation        DECIMAL(15,2),
  issued_date      DATETIME,
  expiration_date  DATETIME,
  status           VARCHAR(50),
  address_text     VARCHAR(255),
  street_number    INT,
  street_name      VARCHAR(255),
  zip              CHAR(5),
  lat              DOUBLE,
  lon              DOUBLE,
  parcel_id_raw    VARCHAR(20),
  sam_address_id   INT,
  pid              VARCHAR(20),
  match_method     VARCHAR(20) NOT NULL DEFAULT 'unmatched',
  INDEX idx_permit_number (permit_number),
  INDEX idx_permit_pid (pid),
  INDEX idx_permit_street (street_name, zip),
  CONSTRAINT fk_permit_address FOREIGN KEY (sam_address_id) REFERENCES address (sam_address_id),
  CONSTRAINT fk_permit_parcel FOREIGN KEY (pid) REFERENCES parcel (pid)
);

-- Warning flags for the chronic problems feature. Computed at the end.
CREATE TABLE building_flag (
  flag_id      INT AUTO_INCREMENT PRIMARY KEY,
  pid          VARCHAR(20) NOT NULL,
  flag_type    VARCHAR(50) NOT NULL,
  occurrences  INT NOT NULL,
  last_seen    DATE,
  unresolved   BOOLEAN NOT NULL,
  INDEX idx_flag_pid (pid),
  CONSTRAINT fk_flag_parcel FOREIGN KEY (pid) REFERENCES parcel (pid)
);

-- Helper tables used while matching. Dropped at the end.
CREATE TABLE stg_assessment (
  pid                 VARCHAR(20),
  cm_id               VARCHAR(20),
  owner_raw           VARCHAR(255),
  owner_clean         VARCHAR(255),
  mailing_address     VARCHAR(255),
  mailing_city        VARCHAR(100),
  mailing_state       VARCHAR(20),
  mailing_zip         CHAR(5),
  mailing_key         VARCHAR(255),
  street_number       INT,
  street_number_text  VARCHAR(20),
  street_name         VARCHAR(255),
  unit                VARCHAR(50),
  city                VARCHAR(100),
  zip                 CHAR(5),
  land_use_code       VARCHAR(10),
  land_use            VARCHAR(100),
  building_type       VARCHAR(100),
  owner_occupied      BOOLEAN,
  res_units           INT,
  year_built          INT,
  total_value         DECIMAL(15,2),
  fiscal_year         SMALLINT,
  INDEX idx_stg_owner (owner_clean, mailing_key)
);

CREATE TABLE tmp_match_int  (row_id INT PRIMARY KEY, sam_address_id INT);
CREATE TABLE tmp_match_text (row_id VARCHAR(30) PRIMARY KEY, sam_address_id INT);


-- =====================================================================
-- 3. OWNERS AND PARCELS (from property assessment)
-- =====================================================================

INSERT INTO stg_assessment
SELECT
  LEFT(TRIM(pid), 20),
  LEFT(NULLIF(TRIM(cm_id), ''), 20),
  LEFT(NULLIF(TRIM(owner), ''), 255),
  COALESCE(norm_owner(owner), 'UNKNOWN OWNER'),
  LEFT(NULLIF(TRIM(mail_street_address), ''), 255),
  LEFT(NULLIF(TRIM(mail_city), ''), 100),
  LEFT(NULLIF(TRIM(mail_state), ''), 20),
  norm_zip(mail_zip_code),
  LEFT(COALESCE(
    NULLIF(CONCAT_WS(' ', norm_street(mail_street_address), norm_zip(mail_zip_code)), ''),
    CONCAT('NO MAILING ADDRESS ', COALESCE(norm_owner(owner), 'UNKNOWN OWNER'))
  ), 255),
  norm_number(st_num),
  LEFT(CONCAT_WS('-', NULLIF(TRIM(st_num), ''), NULLIF(TRIM(st_num2), '')), 20),
  norm_street(st_name),
  LEFT(NULLIF(TRIM(unit_num), ''), 50),
  LEFT(NULLIF(TRIM(city), ''), 100),
  norm_zip(zip_code),
  LEFT(NULLIF(TRIM(lu), ''), 10),
  LEFT(NULLIF(TRIM(lu_desc), ''), 100),
  LEFT(NULLIF(TRIM(bldg_type), ''), 100),
  UPPER(TRIM(own_occ)) = 'Y',
  norm_number(res_units),
  NULLIF(norm_number(yr_built), 0),
  to_decimal(total_value),
  norm_number(fiscal_year)
FROM raw_property_assessment
WHERE NULLIF(TRIM(pid), '') IS NOT NULL;

INSERT INTO owner_group (mailing_key, display_name)
SELECT mailing_key, MIN(owner_clean)
FROM stg_assessment
GROUP BY mailing_key;

INSERT INTO owner (owner_group_id, owner_name, owner_name_clean, mailing_key,
                   mailing_address, mailing_city, mailing_state, mailing_zip)
SELECT g.owner_group_id, MIN(s.owner_raw), s.owner_clean, s.mailing_key,
       MIN(s.mailing_address), MIN(s.mailing_city), MIN(s.mailing_state), MIN(s.mailing_zip)
FROM stg_assessment s
JOIN owner_group g ON g.mailing_key = s.mailing_key
GROUP BY g.owner_group_id, s.owner_clean, s.mailing_key;

INSERT IGNORE INTO parcel (pid, owner_id, cm_id, street_number, street_number_text,
                           street_name, unit, city, zip, land_use_code, land_use,
                           building_type, owner_occupied, res_units, year_built,
                           total_value, fiscal_year)
SELECT s.pid, o.owner_id, s.cm_id, s.street_number, s.street_number_text,
       s.street_name, s.unit, s.city, s.zip, s.land_use_code, s.land_use,
       s.building_type, s.owner_occupied, s.res_units, s.year_built,
       s.total_value, s.fiscal_year
FROM stg_assessment s
JOIN owner o ON o.owner_name_clean = s.owner_clean AND o.mailing_key = s.mailing_key;


-- =====================================================================
-- 4. ADDRESSES (from SAM), linked to parcels by parcel ID
-- =====================================================================

INSERT IGNORE INTO address (sam_address_id, building_id, pid, parcel_id_raw, full_address,
                            num_from, num_to, street_name, unit, neighborhood, zip, lat, lon)
SELECT x.sam_address_id, x.building_id, p.pid, x.parcel_id_raw, x.full_address,
       x.num_from, COALESCE(x.num_to, x.num_from), x.street_name, x.unit,
       x.neighborhood, x.zip, x.lat, x.lon
FROM (
  SELECT
    norm_number(sam_address_id) AS sam_address_id,
    norm_number(building_id) AS building_id,
    LEFT(NULLIF(TRIM(parcel_id), ''), 20) AS parcel_id_raw,
    LEFT(NULLIF(TRIM(full_address), ''), 255) AS full_address,
    COALESCE(norm_number(range_from), norm_number(street_number)) AS num_from,
    norm_number(range_to) AS num_to,
    norm_street(full_street_name) AS street_name,
    LEFT(NULLIF(TRIM(unit), ''), 50) AS unit,
    LEFT(NULLIF(TRIM(mailing_neighborhood), ''), 100) AS neighborhood,
    norm_zip(zip_code) AS zip,
    to_double(point_y) AS lat,
    to_double(point_x) AS lon
  FROM raw_sam_addresses
) x
LEFT JOIN parcel p ON p.pid = x.parcel_id_raw
WHERE x.sam_address_id IS NOT NULL;


-- =====================================================================
-- 5. COMPLAINT CATEGORIES (from 311 types)
-- Check the result with: SELECT * FROM complaint_category ORDER BY category;
-- and fix any type that landed in the wrong bucket.
-- =====================================================================

INSERT INTO complaint_category (type, category, is_health_safety)
SELECT t,
  CASE
    WHEN UPPER(t) LIKE '%HEAT%' THEN 'heat'
    WHEN UPPER(t) LIKE '%RODENT%' OR UPPER(t) LIKE '%PEST%' OR UPPER(t) LIKE '%BED BUG%'
      OR UPPER(t) LIKE '%MICE%' OR UPPER(t) LIKE '%ROACH%' OR UPPER(t) LIKE '%INSECT%' THEN 'pests'
    WHEN UPPER(t) LIKE '%MOLD%' THEN 'mold'
    WHEN UPPER(t) LIKE '%LEAK%' OR UPPER(t) LIKE '%PLUMBING%' OR UPPER(t) LIKE '%SEWER%'
      OR UPPER(t) LIKE '%FLOOD%' OR UPPER(t) LIKE '%WATER%' THEN 'water'
    WHEN UPPER(t) LIKE '%ELEVATOR%' THEN 'elevator'
    WHEN UPPER(t) LIKE '%LIVING CONDITION%' OR UPPER(t) LIKE '%HOUSING%'
      OR UPPER(t) LIKE '%POOR CONDITION%' OR UPPER(t) LIKE '%UNSANITARY%' THEN 'housing'
    WHEN UPPER(t) LIKE '%TRASH%' OR UPPER(t) LIKE '%GARBAGE%' OR UPPER(t) LIKE '%DUMPSTER%'
      OR UPPER(t) LIKE '%RECYCL%' OR UPPER(t) LIKE '%BULK ITEM%' OR UPPER(t) LIKE '%LITTER%' THEN 'trash'
    WHEN UPPER(t) LIKE '%NOISE%' THEN 'noise'
    ELSE 'other'
  END,
  FALSE
FROM (
  SELECT DISTINCT LEFT(COALESCE(NULLIF(TRIM(type), ''), 'Unknown'), 255) AS t
  FROM raw_311
) types;

UPDATE complaint_category
SET is_health_safety = TRUE
WHERE category IN ('heat', 'pests', 'mold', 'water', 'elevator', 'housing');


-- =====================================================================
-- 6. VIOLATIONS, matched to addresses
-- =====================================================================

INSERT INTO violation (case_no, status, status_date, code, description, address_text,
                       street_number, street_name, zip, lat, lon, sam_id_raw)
SELECT
  LEFT(NULLIF(TRIM(case_no), ''), 50),
  LEFT(NULLIF(TRIM(status), ''), 50),
  to_datetime(status_dttm),
  LEFT(NULLIF(TRIM(code), ''), 50),
  NULLIF(TRIM(description), ''),
  LEFT(NULLIF(TRIM(CONCAT_WS(' ', NULLIF(TRIM(violation_stno), ''),
                                  NULLIF(TRIM(violation_street), ''),
                                  NULLIF(TRIM(violation_suffix), ''))), ''), 255),
  norm_number(violation_stno),
  norm_street(CONCAT_WS(' ', violation_street, violation_suffix)),
  norm_zip(violation_zip),
  to_double(latitude),
  to_double(longitude),
  norm_number(sam_id)
FROM raw_violations;

-- Match step 1: the city already gave us a SAM id
UPDATE violation v
JOIN address a ON a.sam_address_id = v.sam_id_raw
SET v.sam_address_id = a.sam_address_id,
    v.match_method = 'sam_id';

-- Match step 2: same street and ZIP, house number inside the SAM number range
TRUNCATE tmp_match_int;
INSERT INTO tmp_match_int (row_id, sam_address_id)
SELECT v.violation_id, MIN(a.sam_address_id)
FROM violation v
JOIN address a
  ON a.street_name = v.street_name
 AND a.zip = v.zip
 AND v.street_number BETWEEN a.num_from AND a.num_to
WHERE v.sam_address_id IS NULL
  AND a.unit IS NULL
GROUP BY v.violation_id;

UPDATE violation v
JOIN tmp_match_int m ON m.row_id = v.violation_id
SET v.sam_address_id = m.sam_address_id,
    v.match_method = 'address';

-- Carry the parcel over from the matched address
UPDATE violation v
JOIN address a ON a.sam_address_id = v.sam_address_id
SET v.pid = a.pid;


-- =====================================================================
-- 7. 311 SERVICE REQUESTS, matched to addresses
-- This is the slow part: about 1.6 million rows.
-- =====================================================================

-- Loaded one year at a time, so each step stays short and you can see progress.
-- The years are relative to today, so this keeps working next year too.

DELIMITER $$

CREATE PROCEDURE load_311_year(IN y INT)
BEGIN
  INSERT IGNORE INTO service_request (case_id, type, reason, department, status, opened, closed,
                                      address_text, street_number, street_name, zip,
                                      neighborhood, lat, lon, source_year)
  SELECT
    LEFT(TRIM(r.case_enquiry_id), 30),
    LEFT(COALESCE(NULLIF(TRIM(r.type), ''), 'Unknown'), 255),
    LEFT(NULLIF(TRIM(r.reason), ''), 255),
    LEFT(NULLIF(TRIM(r.department), ''), 100),
    LEFT(NULLIF(TRIM(r.case_status), ''), 30),
    to_datetime(r.open_dt),
    to_datetime(r.closed_dt),
    LEFT(NULLIF(TRIM(REPLACE(r.location, '&amp;', '&')), ''), 255),
    norm_number(COALESCE(NULLIF(TRIM(r.location_street_name), ''),
                         SUBSTRING_INDEX(TRIM(r.location), '  ', 1))),
    norm_street_from_line(COALESCE(NULLIF(TRIM(r.location_street_name), ''),
                                   SUBSTRING_INDEX(TRIM(r.location), '  ', 1))),
    COALESCE(norm_zip(r.location_zipcode),
             norm_zip(REGEXP_SUBSTR(TRIM(r.location), '[0-9]{5}$'))),
    LEFT(NULLIF(TRIM(r.neighborhood), ''), 255),
    to_double(r.latitude),
    to_double(r.longitude),
    y
  FROM raw_311 r
  WHERE r.source_file = CAST(y AS CHAR)
    AND NULLIF(TRIM(r.case_enquiry_id), '') IS NOT NULL;
END$$

DELIMITER ;

CALL load_311_year(YEAR(CURDATE()) - 5);
CALL load_311_year(YEAR(CURDATE()) - 4);
CALL load_311_year(YEAR(CURDATE()) - 3);
CALL load_311_year(YEAR(CURDATE()) - 2);
CALL load_311_year(YEAR(CURDATE()) - 1);
CALL load_311_year(YEAR(CURDATE()));

-- Intersections have no house number, so they can only be used by location
UPDATE service_request
SET match_method = 'intersection'
WHERE address_text LIKE 'INTERSECTION%';

TRUNCATE tmp_match_text;
INSERT INTO tmp_match_text (row_id, sam_address_id)
SELECT sr.case_id, MIN(a.sam_address_id)
FROM service_request sr
JOIN address a
  ON a.street_name = sr.street_name
 AND a.zip = sr.zip
 AND sr.street_number BETWEEN a.num_from AND a.num_to
WHERE sr.street_number IS NOT NULL
  AND a.unit IS NULL
GROUP BY sr.case_id;

UPDATE service_request sr
JOIN tmp_match_text m ON m.row_id = sr.case_id
SET sr.sam_address_id = m.sam_address_id,
    sr.match_method = 'address';


-- =====================================================================
-- 8. PERMITS, matched by parcel ID first, then by address
-- =====================================================================

INSERT INTO permit (permit_number, work_type, permit_type, description, applicant, valuation,
                    issued_date, expiration_date, status, address_text, street_number,
                    street_name, zip, lat, lon, parcel_id_raw)
SELECT
  LEFT(NULLIF(TRIM(permitnumber), ''), 50),
  LEFT(NULLIF(TRIM(worktype), ''), 50),
  LEFT(NULLIF(TRIM(permittypedescr), ''), 255),
  NULLIF(TRIM(description), ''),
  LEFT(NULLIF(TRIM(applicant), ''), 255),
  to_decimal(declared_valuation),
  to_datetime(issued_date),
  to_datetime(expiration_date),
  LEFT(NULLIF(TRIM(status), ''), 50),
  LEFT(NULLIF(TRIM(address), ''), 255),
  norm_number(address),
  norm_street_from_line(address),
  norm_zip(zip),
  to_double(y_latitude),
  to_double(x_longitude),
  LEFT(NULLIF(TRIM(parcel_id), ''), 20)
FROM raw_permits;

UPDATE permit pm
JOIN parcel p ON p.pid = pm.parcel_id_raw
SET pm.pid = p.pid,
    pm.match_method = 'parcel_id';

TRUNCATE tmp_match_int;
INSERT INTO tmp_match_int (row_id, sam_address_id)
SELECT pm.permit_id, MIN(a.sam_address_id)
FROM permit pm
JOIN address a
  ON a.street_name = pm.street_name
 AND a.zip = pm.zip
 AND pm.street_number BETWEEN a.num_from AND a.num_to
WHERE a.unit IS NULL
GROUP BY pm.permit_id;

UPDATE permit pm
JOIN tmp_match_int m ON m.row_id = pm.permit_id
SET pm.sam_address_id = m.sam_address_id;

UPDATE permit pm
JOIN address a ON a.sam_address_id = pm.sam_address_id
SET pm.pid = a.pid,
    pm.match_method = 'address'
WHERE pm.pid IS NULL
  AND a.pid IS NOT NULL;


-- =====================================================================
-- 9. BUILDING FLAGS (chronic problems, last 2 years of 311)
-- =====================================================================

-- 3 or more heat complaints
INSERT INTO building_flag (pid, flag_type, occurrences, last_seen, unresolved)
SELECT a.pid, 'repeat_no_heat', COUNT(*), DATE(MAX(sr.opened)),
       COALESCE(MAX(sr.status <> 'Closed'), FALSE)
FROM service_request sr
JOIN address a ON a.sam_address_id = sr.sam_address_id
JOIN complaint_category c ON c.type = sr.type
WHERE c.category = 'heat'
  AND a.pid IS NOT NULL
  AND sr.opened >= NOW() - INTERVAL 2 YEAR
GROUP BY a.pid
HAVING COUNT(*) >= 3;

-- 3 or more pest complaints
INSERT INTO building_flag (pid, flag_type, occurrences, last_seen, unresolved)
SELECT a.pid, 'repeat_pests', COUNT(*), DATE(MAX(sr.opened)),
       COALESCE(MAX(sr.status <> 'Closed'), FALSE)
FROM service_request sr
JOIN address a ON a.sam_address_id = sr.sam_address_id
JOIN complaint_category c ON c.type = sr.type
WHERE c.category = 'pests'
  AND a.pid IS NOT NULL
  AND sr.opened >= NOW() - INTERVAL 2 YEAR
GROUP BY a.pid
HAVING COUNT(*) >= 3;

-- 2 or more water or leak complaints
INSERT INTO building_flag (pid, flag_type, occurrences, last_seen, unresolved)
SELECT a.pid, 'repeat_water', COUNT(*), DATE(MAX(sr.opened)),
       COALESCE(MAX(sr.status <> 'Closed'), FALSE)
FROM service_request sr
JOIN address a ON a.sam_address_id = sr.sam_address_id
JOIN complaint_category c ON c.type = sr.type
WHERE c.category = 'water'
  AND a.pid IS NOT NULL
  AND sr.opened >= NOW() - INTERVAL 2 YEAR
GROUP BY a.pid
HAVING COUNT(*) >= 2;

-- Any open code violation
INSERT INTO building_flag (pid, flag_type, occurrences, last_seen, unresolved)
SELECT pid, 'open_violations', COUNT(*), DATE(MAX(status_date)), TRUE
FROM violation
WHERE status = 'Open'
  AND pid IS NOT NULL
GROUP BY pid;

-- Open violations older than 90 days
INSERT INTO building_flag (pid, flag_type, occurrences, last_seen, unresolved)
SELECT pid, 'long_open_violation', COUNT(*), DATE(MIN(status_date)), TRUE
FROM violation
WHERE status = 'Open'
  AND pid IS NOT NULL
  AND status_date < NOW() - INTERVAL 90 DAY
GROUP BY pid;


-- =====================================================================
-- 10. LANDLORD PORTFOLIO VIEW (for the landlord search feature)
-- =====================================================================

CREATE VIEW v_owner_portfolio AS
SELECT
  g.owner_group_id,
  g.display_name,
  g.mailing_key,
  COUNT(DISTINCT o.owner_id)   AS owner_names,
  COUNT(DISTINCT p.pid)        AS parcels,
  COUNT(DISTINCT v.violation_id) AS total_violations,
  COUNT(DISTINCT CASE WHEN v.status = 'Open' THEN v.violation_id END) AS open_violations,
  COUNT(DISTINCT f.pid)        AS flagged_parcels
FROM owner_group g
JOIN owner o       ON o.owner_group_id = g.owner_group_id
JOIN parcel p      ON p.owner_id = o.owner_id
LEFT JOIN violation v     ON v.pid = p.pid
LEFT JOIN building_flag f ON f.pid = p.pid
GROUP BY g.owner_group_id, g.display_name, g.mailing_key;


-- =====================================================================
-- 11. CLEAN UP AND REPORT
-- =====================================================================

DROP TABLE IF EXISTS stg_assessment;
DROP TABLE IF EXISTS tmp_match_int;
DROP TABLE IF EXISTS tmp_match_text;
DROP PROCEDURE IF EXISTS load_311_year;

SELECT 'owner_group' AS table_name, COUNT(*) AS row_count FROM owner_group
UNION ALL SELECT 'owner', COUNT(*) FROM owner
UNION ALL SELECT 'parcel', COUNT(*) FROM parcel
UNION ALL SELECT 'address', COUNT(*) FROM address
UNION ALL SELECT 'complaint_category', COUNT(*) FROM complaint_category
UNION ALL SELECT 'violation', COUNT(*) FROM violation
UNION ALL SELECT 'service_request', COUNT(*) FROM service_request
UNION ALL SELECT 'permit', COUNT(*) FROM permit
UNION ALL SELECT 'building_flag', COUNT(*) FROM building_flag;

-- Match rates: how many records we connected, and how
SELECT 'violation' AS table_name, match_method, COUNT(*) AS row_count,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct
FROM violation GROUP BY match_method
UNION ALL
SELECT 'service_request', match_method, COUNT(*),
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)
FROM service_request GROUP BY match_method
UNION ALL
SELECT 'permit', match_method, COUNT(*),
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)
FROM permit GROUP BY match_method;

SELECT 'addresses linked to a parcel' AS check_name,
       ROUND(100 * SUM(pid IS NOT NULL) / COUNT(*), 1) AS pct
FROM address;
