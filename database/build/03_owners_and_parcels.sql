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
