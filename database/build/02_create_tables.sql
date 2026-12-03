SELECT CONCAT(NOW(), '  Step 2 of 10: creating tables') AS progress;
-- above is just a progress message for the terminal, not a real query

-- =====================================================================
-- 2. Create the tables, already in third normal form (3NF): every
--    column depends on its own table's primary key and nothing else.
--    Anything that can be reached with a join is not stored twice.
-- =====================================================================

DROP VIEW IF EXISTS v_owner_portfolio;

-- turn off foreign key checks so the tables can be dropped in any order
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS building_flag, permit, service_request, violation, violation_case,
                     complaint_category, address, parcel, owner, owner_group;
SET FOREIGN_KEY_CHECKS = 1;

-- Owners who share a tax mailing address (one landlord, many LLCs).
-- The mailing address lives here and not in owner, because it decides
-- the group (otherwise owner_group_id would depend on mailing_key).
CREATE TABLE owner_group (
  owner_group_id INT AUTO_INCREMENT PRIMARY KEY,
  mailing_key    VARCHAR(255) UNIQUE
);

CREATE TABLE owner (
  owner_id       INT AUTO_INCREMENT PRIMARY KEY,
  owner_group_id INT,
  owner_name     VARCHAR(255),
  INDEX idx_owner_name (owner_name),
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
-- num_from and num_to hold a range, so 6-10 A St covers 6 through 10.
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
  INDEX idx_address_street_zip (street, zip),               -- matching 311 to addresses
  INDEX idx_address_street_num (street, num_from, num_to),  -- the address search
  INDEX idx_address_lat_lon (lat, lon),                     -- buildings in the map view
  FOREIGN KEY (pid) REFERENCES parcel (pid)
);

-- Sorts the 311 complaint types into a few categories
CREATE TABLE complaint_category (
  type     VARCHAR(255) PRIMARY KEY,
  category VARCHAR(30)
);

-- One case can have several violations, and they all share the same
-- address, status, and status date. Those depend on the case, not on
-- each violation, so they live here, one row per case.
CREATE TABLE violation_case (
  case_no        VARCHAR(50) PRIMARY KEY,
  sam_address_id INT,
  status         VARCHAR(50),
  status_date    DATETIME,
  FOREIGN KEY (sam_address_id) REFERENCES address (sam_address_id)
);

-- A violation reaches its address through its case, and its parcel
-- through address.pid, so neither is stored here.
CREATE TABLE violation (
  violation_id INT AUTO_INCREMENT PRIMARY KEY,
  case_no      VARCHAR(50),
  description  TEXT,
  FOREIGN KEY (case_no) REFERENCES violation_case (case_no)
);

-- 311 complaints. The house number, street, and ZIP are only used to
-- find sam_address_id while loading, so they are not stored.
CREATE TABLE service_request (
  case_id        VARCHAR(30) PRIMARY KEY,
  type           VARCHAR(255),
  status         VARCHAR(30),
  opened         DATETIME,
  closed         DATETIME,
  address_text   VARCHAR(255),
  lat            DOUBLE,
  lon            DOUBLE,
  sam_address_id INT,
  INDEX idx_request_lat_lon (lat, lon),   -- complaints near a building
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
