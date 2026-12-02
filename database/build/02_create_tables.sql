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
