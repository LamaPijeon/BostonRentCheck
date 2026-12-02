-- Buildings inside the map view with their number of violations and
-- warnings, worst first

-- one row per building, placed at the middle of its addresses
WITH in_view AS (
  SELECT pid, MIN(full_address) AS address, AVG(lat) AS lat, AVG(lon) AS lon
  FROM address
  WHERE lat BETWEEN %s AND %s
    AND lon BETWEEN %s AND %s
    AND pid IS NOT NULL
  GROUP BY pid
  LIMIT 500
),

-- violations per building (a violation reaches its building through
-- its case and then the address)
violation_counts AS (
  SELECT a.pid, COUNT(*) AS violations
  FROM in_view b
  JOIN address a        ON a.pid = b.pid
  JOIN violation_case c ON c.sam_address_id = a.sam_address_id
  JOIN violation v      ON v.case_no = c.case_no
  GROUP BY a.pid
),

-- warnings per building
flag_counts AS (
  SELECT f.pid, COUNT(*) AS flags
  FROM in_view b
  JOIN building_flag f ON f.pid = b.pid
  GROUP BY f.pid
)

-- buildings with no violations or warnings get 0 instead of NULL
SELECT
  b.pid,
  b.address,
  b.lat,
  b.lon,
  COALESCE(vc.violations, 0) AS violations,
  COALESCE(fc.flags, 0)      AS flags
FROM in_view b
LEFT JOIN violation_counts vc ON vc.pid = b.pid
LEFT JOIN flag_counts fc      ON fc.pid = b.pid
ORDER BY flags DESC, violations DESC;
