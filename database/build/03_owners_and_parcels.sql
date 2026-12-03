SELECT CONCAT(NOW(), '  Step 3 of 10: owners and parcels') AS progress;
-- above is just a progress message for the terminal, not a real query

-- =====================================================================
-- 3. Owners and parcels (from property assessment)
-- The mailing key is the cleaned mailing address plus ZIP, like
-- 151 TREMONT ST 02111. Owners with the same key are one group.
-- =====================================================================

-- one group per mailing key (blank keys get no group)
INSERT INTO owner_group (mailing_key)
SELECT DISTINCT mailing_key
FROM (
  SELECT CONCAT_WS(' ', clean_street(mail_street_address), clean_zip(mail_zip_code)) AS mailing_key
  FROM raw_property_assessment
) keys_list
WHERE mailing_key <> '';

-- one owner per name and group
INSERT INTO owner (owner_name, owner_group_id)
SELECT DISTINCT UPPER(TRIM(r.owner)), g.owner_group_id
FROM raw_property_assessment r
LEFT JOIN owner_group g
  ON g.mailing_key = CONCAT_WS(' ', clean_street(r.mail_street_address), clean_zip(r.mail_zip_code));

-- IGNORE skips repeated rows for the same pid in the city data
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
LEFT JOIN owner_group g
  ON g.mailing_key = CONCAT_WS(' ', clean_street(r.mail_street_address), clean_zip(r.mail_zip_code))
LEFT JOIN owner o
  ON o.owner_name = UPPER(TRIM(r.owner))
 AND (o.owner_group_id = g.owner_group_id
      OR (o.owner_group_id IS NULL AND g.owner_group_id IS NULL));   -- owners with no group
