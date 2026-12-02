-- Finds the building for a typed address like 124 Commonwealth Ave.
-- Splits the text into a street number and a street name, cleans the
-- street name the same way the build did, then matches the number
-- inside the address range (so 8 A St matches 6-10 A St).
-- Prefers the whole building over a single unit.
-- Parameter: the typed address, twice (street part, then number part).
SELECT
  a.pid,
  a.full_address AS address,
  a.lat,
  a.lon,
  o.owner_name,
  p.land_use,
  p.year_built
FROM address a
JOIN parcel p ON p.pid = a.pid
LEFT JOIN owner o ON o.owner_id = p.owner_id
WHERE a.street = clean_street(TRIM(REGEXP_REPLACE(%s, '^[0-9]+[A-Za-z]?(-[0-9]+)? *', '')))
  AND CAST(REGEXP_SUBSTR(%s, '^[0-9]+') AS UNSIGNED) BETWEEN a.num_from AND a.num_to
ORDER BY a.unit IS NOT NULL, a.sam_address_id
LIMIT 1;
