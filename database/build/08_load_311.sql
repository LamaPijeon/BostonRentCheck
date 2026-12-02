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
