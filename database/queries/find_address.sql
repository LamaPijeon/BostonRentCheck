-- Finds the building for a typed address, like 124 Commonwealth Ave.
-- Parameters: the typed address, twice.

WITH typed AS (
  -- split 151 Tremont St 27-D into the number 151 and the rest
  SELECT
    CAST(REGEXP_SUBSTR(%s, '^[0-9]+') AS UNSIGNED) AS num,
    TRIM(REGEXP_REPLACE(%s, '^[0-9]+[A-Za-z]?(-[0-9]+[A-Za-z]?)? *', '')) AS rest
),
cleaned AS (
  -- drop a unit at the end (a last word with a digit, like 27-D),
  -- then clean the street name the same way the build did
  SELECT num, clean_street(REGEXP_REPLACE(rest, ' [A-Za-z0-9-]*[0-9][A-Za-z0-9-]*$', '')) AS street
  FROM typed
)
SELECT
  a.pid,
  a.full_address AS address,
  a.lat,
  a.lon,
  o.owner_name,
  p.land_use,
  p.year_built
FROM cleaned t
JOIN address a ON a.street = t.street
              AND t.num BETWEEN a.num_from AND a.num_to   -- so 8 A St finds 6-10 A St
JOIN parcel p ON p.pid = a.pid
LEFT JOIN owner o ON o.owner_id = p.owner_id
ORDER BY a.unit IS NOT NULL   -- the whole building before single units
LIMIT 1;
