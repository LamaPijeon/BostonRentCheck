-- =====================================================================
-- BostonRentCheck: load the raw CSVs into MySQL
--
-- Run from Terminal in the project folder, after download_data.py:
--   mysql --local-infile=1 -u root -p < database/load_raw_data.sql
--
-- Each raw_ table is an exact copy of one CSV. Every column is TEXT,
-- so nothing gets rejected while loading. Cleaning happens later in
-- build_clean_tables.sql.
-- =====================================================================

-- Allow the server to read files sent from the mysql client
SET GLOBAL local_infile = 1;

CREATE DATABASE IF NOT EXISTS boston_rent
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE boston_rent;

-- property_assessment.csv
DROP TABLE IF EXISTS raw_property_assessment;
CREATE TABLE raw_property_assessment (
  pid TEXT,
  cm_id TEXT,
  gis_id TEXT,
  st_num TEXT,
  st_alpha TEXT,
  st_num2 TEXT,
  st_name TEXT,
  unit_num TEXT,
  city TEXT,
  zip_code TEXT,
  bldg_seq TEXT,
  num_bldgs TEXT,
  luc TEXT,
  lu TEXT,
  lu_desc TEXT,
  bldg_type TEXT,
  own_occ TEXT,
  owner TEXT,
  mail_addressee TEXT,
  mail_street_address TEXT,
  mail_city TEXT,
  mail_state TEXT,
  mail_zip_code TEXT,
  res_floor TEXT,
  cd_floor TEXT,
  res_units TEXT,
  com_units TEXT,
  rc_units TEXT,
  land_sf TEXT,
  gross_area TEXT,
  living_area TEXT,
  land_value TEXT,
  bldg_value TEXT,
  sfyi_value TEXT,
  total_value TEXT,
  gross_tax TEXT,
  yr_built TEXT,
  yr_remodel TEXT,
  structure_class TEXT,
  roof_structure TEXT,
  roof_cover TEXT,
  int_wall TEXT,
  ext_fnished TEXT,
  int_cond TEXT,
  ext_cond TEXT,
  overall_cond TEXT,
  bed_rms TEXT,
  full_bth TEXT,
  hlf_bth TEXT,
  kitchens TEXT,
  tt_rms TEXT,
  bdrm_cond TEXT,
  bthrm_style1 TEXT,
  bthrm_style2 TEXT,
  bthrm_style3 TEXT,
  kitchen_type TEXT,
  kitchen_style1 TEXT,
  kitchen_style2 TEXT,
  kitchen_style3 TEXT,
  heat_type TEXT,
  heat_system TEXT,
  ac_type TEXT,
  fireplaces TEXT,
  orientation TEXT,
  num_parking TEXT,
  prop_view TEXT,
  corner_unit TEXT
);
LOAD DATA LOCAL INFILE 'data/raw/property_assessment.csv'
INTO TABLE raw_property_assessment
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' ESCAPED BY ''
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

-- sam_addresses.csv
DROP TABLE IF EXISTS raw_sam_addresses;
CREATE TABLE raw_sam_addresses (
  sam_address_id TEXT,
  building_id TEXT,
  relationship_type TEXT,
  full_address TEXT,
  street_number TEXT,
  is_range TEXT,
  range_from TEXT,
  range_to TEXT,
  unit TEXT,
  full_street_name TEXT,
  street_id TEXT,
  street_prefix TEXT,
  street_body TEXT,
  street_suffix_abbr TEXT,
  street_full_suffix TEXT,
  street_suffix_dir TEXT,
  street_number_sort TEXT,
  mailing_neighborhood TEXT,
  zip_code TEXT,
  x_coord TEXT,
  y_coord TEXT,
  sam_street_id TEXT,
  ward TEXT,
  map_par_id TEXT,
  parcel_id TEXT,
  segment_id TEXT,
  trash_day TEXT,
  created_date TEXT,
  last_edited_date TEXT,
  shape_wkt TEXT,
  point_x TEXT,
  point_y TEXT
);
LOAD DATA LOCAL INFILE 'data/raw/sam_addresses.csv'
INTO TABLE raw_sam_addresses
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' ESCAPED BY ''
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

-- violations.csv
DROP TABLE IF EXISTS raw_violations;
CREATE TABLE raw_violations (
  case_no TEXT,
  ap_case_defn_key TEXT,
  status_dttm TEXT,
  status TEXT,
  code TEXT,
  value TEXT,
  description TEXT,
  violation_stno TEXT,
  violation_sthigh TEXT,
  violation_street TEXT,
  violation_suffix TEXT,
  violation_city TEXT,
  violation_state TEXT,
  violation_zip TEXT,
  ward TEXT,
  contact_addr1 TEXT,
  contact_addr2 TEXT,
  contact_city TEXT,
  contact_state TEXT,
  contact_zip TEXT,
  sam_id TEXT,
  latitude TEXT,
  longitude TEXT,
  location TEXT
);
LOAD DATA LOCAL INFILE 'data/raw/violations.csv'
INTO TABLE raw_violations
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' ESCAPED BY ''
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

-- permits.csv
DROP TABLE IF EXISTS raw_permits;
CREATE TABLE raw_permits (
  permitnumber TEXT,
  worktype TEXT,
  permittypedescr TEXT,
  description TEXT,
  comments TEXT,
  applicant TEXT,
  declared_valuation TEXT,
  total_fees TEXT,
  issued_date TEXT,
  expiration_date TEXT,
  status TEXT,
  occupancytype TEXT,
  sq_feet TEXT,
  address TEXT,
  city TEXT,
  state TEXT,
  zip TEXT,
  ward TEXT,
  property_id TEXT,
  parcel_id TEXT,
  gpsy TEXT,
  gpsx TEXT,
  y_latitude TEXT,
  x_longitude TEXT
);
LOAD DATA LOCAL INFILE 'data/raw/permits.csv'
INTO TABLE raw_permits
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' ESCAPED BY ''
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

-- 311.csv
DROP TABLE IF EXISTS raw_311;
CREATE TABLE raw_311 (
  case_enquiry_id TEXT,
  open_dt TEXT,
  sla_target_dt TEXT,
  closed_dt TEXT,
  on_time TEXT,
  case_status TEXT,
  closure_reason TEXT,
  case_title TEXT,
  subject TEXT,
  reason TEXT,
  type TEXT,
  queue TEXT,
  department TEXT,
  submitted_photo TEXT,
  closed_photo TEXT,
  location TEXT,
  fire_district TEXT,
  pwd_district TEXT,
  city_council_district TEXT,
  police_district TEXT,
  neighborhood TEXT,
  neighborhood_services_district TEXT,
  ward TEXT,
  precinct TEXT,
  location_street_name TEXT,
  location_zipcode TEXT,
  latitude TEXT,
  longitude TEXT,
  geom_4326 TEXT,
  source TEXT
);
LOAD DATA LOCAL INFILE 'data/raw/311.csv'
INTO TABLE raw_311
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' ESCAPED BY ''
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

-- How many rows each table got
SELECT 'raw_property_assessment' AS table_name, COUNT(*) AS row_count FROM raw_property_assessment
UNION ALL SELECT 'raw_sam_addresses', COUNT(*) FROM raw_sam_addresses
UNION ALL SELECT 'raw_violations', COUNT(*) FROM raw_violations
UNION ALL SELECT 'raw_permits', COUNT(*) FROM raw_permits
UNION ALL SELECT 'raw_311', COUNT(*) FROM raw_311;
