-- =====================================================================
-- BostonRentCheck: put the clean tables in third normal form (3NF)
--
-- Run once, right after build_clean_tables.sql:
--   mysql -u root -p boston_rent < database/normalize_3nf.sql
--
-- It removes columns that depend on another non-key column instead of
-- on the primary key. The data stays the same, you just get it with a
-- join instead of storing it twice.
--
-- Already ran an older version of this file? Run it with --force:
--   mysql --force -u root -p boston_rent < database/normalize_3nf.sql
-- Steps that were already done show a Cannot DROP error and get
-- skipped, and the new steps still run.
-- =====================================================================

USE boston_rent;


-- ---------------------------------------------------------------------
-- 1. Violation cases
--    One case can have several violations, and every violation in a
--    case has the same address, status, and status date. So those
--    depend on case_no, not on violation_id (transitive). They move
--    to their own table, one row per case.
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS violation_case (
  case_no        VARCHAR(50) PRIMARY KEY,
  sam_address_id INT,
  status         VARCHAR(50),
  status_date    DATETIME,
  FOREIGN KEY (sam_address_id) REFERENCES address (sam_address_id)
);

INSERT IGNORE INTO violation_case (case_no, sam_address_id, status, status_date)
SELECT case_no, MIN(sam_address_id), MIN(status), MIN(status_date)
FROM violation
WHERE case_no IS NOT NULL AND case_no <> ''
GROUP BY case_no;


-- ---------------------------------------------------------------------
-- 2. Rebuild the landlord view, so it no longer uses the columns
--    removed below. A violation now finds its parcel through
--    its case, then the address.
-- ---------------------------------------------------------------------

DROP VIEW IF EXISTS v_owner_portfolio;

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
JOIN owner o               ON o.owner_group_id = g.owner_group_id
JOIN parcel p              ON p.owner_id = o.owner_id
LEFT JOIN address a        ON a.pid = p.pid
LEFT JOIN violation_case c ON c.sam_address_id = a.sam_address_id
LEFT JOIN violation v      ON v.case_no = c.case_no
LEFT JOIN building_flag f  ON f.pid = p.pid
GROUP BY g.owner_group_id, g.mailing_key;


-- ---------------------------------------------------------------------
-- 3. owner.mailing_key
--    The mailing key decides the owner group, so storing it here too
--    means owner_group_id depends on mailing_key (transitive).
--    owner_group already has it.
-- ---------------------------------------------------------------------

ALTER TABLE owner
  DROP INDEX owner_name,          -- the old unique (owner_name, mailing_key)
  DROP COLUMN mailing_key,
  ADD INDEX idx_owner_name (owner_name);


-- ---------------------------------------------------------------------
-- 4. violation.pid
--    The address already decides the parcel (address.pid), so pid
--    depends on sam_address_id (transitive).
-- ---------------------------------------------------------------------

ALTER TABLE violation
  DROP FOREIGN KEY violation_ibfk_2,   -- the foreign key on pid
  DROP COLUMN pid;


-- ---------------------------------------------------------------------
-- 5. violation.sam_address_id, status, and status_date
--    These now live in violation_case (step 1). Each violation links
--    to its case instead.
-- ---------------------------------------------------------------------

ALTER TABLE violation
  DROP FOREIGN KEY violation_ibfk_1,   -- the foreign key on sam_address_id
  DROP COLUMN sam_address_id,
  DROP COLUMN status,
  DROP COLUMN status_date,
  ADD FOREIGN KEY (case_no) REFERENCES violation_case (case_no);


-- ---------------------------------------------------------------------
-- 6. service_request.house_number, street, zip
--    These were pulled out of address_text, so they depend on it, not
--    on case_id. They were only needed to match requests to addresses,
--    which the build already did.
-- ---------------------------------------------------------------------

ALTER TABLE service_request
  DROP COLUMN house_number,
  DROP COLUMN street,
  DROP COLUMN zip;
