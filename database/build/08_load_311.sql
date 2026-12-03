SELECT CONCAT(NOW(), '  Step 8 of 10: loading 311 and matching it to addresses') AS progress;
-- above is just a progress message for the terminal, not a real query

-- =====================================================================
-- 8. 311 requests: no address ID, so we match by street, ZIP, and number
-- This is the slow part (about 1.6 million rows).
-- =====================================================================

-- First clean up each raw request once, into a temporary work table.
-- (Cleaning inside the join instead would redo the cleanup for every
-- address it compares against, which takes far longer.)
DROP TEMPORARY TABLE IF EXISTS clean_311;

CREATE TEMPORARY TABLE clean_311 AS
SELECT
  case_enquiry_id AS case_id,
  IFNULL(NULLIF(type, ''), 'Unknown') AS type,
  case_status AS status,
  to_datetime(open_dt) AS opened,
  to_datetime(closed_dt) AS closed,
  REPLACE(location, '&amp;', '&') AS address_text,
  to_number(latitude) AS lat,
  to_number(longitude) AS lon,
  CAST(REGEXP_SUBSTR(location_street_name, '^[0-9]+') AS UNSIGNED) AS house_number,
  -- remove the house number (like 115 or 1295-1297) before cleaning the street
  clean_street(REGEXP_REPLACE(location_street_name, '^[0-9]+[A-Z]?(-[0-9]+[A-Z]?)? ', '')) AS street,
  -- older years leave the ZIP column blank, so fall back to the end of the location text
  IFNULL(clean_zip(location_zipcode), clean_zip(REGEXP_SUBSTR(TRIM(location), '[0-9]{5}$'))) AS zip
FROM raw_311;

-- Then save each request with its address (whole buildings only, not
-- single units). IGNORE: if a request matches more than one address,
-- keep the first.
INSERT IGNORE INTO service_request (case_id, type, status, opened, closed, address_text,
                                    lat, lon, sam_address_id)
SELECT r.case_id, r.type, r.status, r.opened, r.closed, r.address_text, r.lat, r.lon,
       a.sam_address_id
FROM clean_311 r
LEFT JOIN address a
  ON a.street = r.street
 AND a.zip = r.zip
 AND r.house_number BETWEEN a.num_from AND a.num_to
 AND a.unit IS NULL;

-- The work table is not part of the database, so remove it
DROP TEMPORARY TABLE clean_311;
