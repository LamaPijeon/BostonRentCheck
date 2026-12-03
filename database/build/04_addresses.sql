SELECT CONCAT(NOW(), '  Step 4 of 10: addresses') AS progress;
-- above is just a progress message for the terminal, not a real query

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
  IFNULL(NULLIF(s.range_to, ''), NULLIF(s.street_number_sort, '')),
  NULLIF(s.unit, ''),
  clean_zip(s.zip_code),
  to_number(s.point_y),
  to_number(s.point_x)
FROM raw_sam_addresses s
LEFT JOIN parcel p ON p.pid = s.parcel_id;
