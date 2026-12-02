-- Buildings inside the map view, one dot per parcel, with how many
-- violations and warnings each has, worst first. The inner query finds
-- parcels in the box first, so the counts only run for buildings on screen.
-- Parameters: south, north, west, east.
SELECT
  b.pid,
  b.address,
  b.lat,
  b.lon,
  (SELECT COUNT(*)
     FROM address a
     JOIN violation_case c ON c.sam_address_id = a.sam_address_id
     JOIN violation v      ON v.case_no = c.case_no
    WHERE a.pid = b.pid)                                  AS violations,
  (SELECT COUNT(*) FROM building_flag f WHERE f.pid = b.pid) AS flags
FROM (
  SELECT
    pid,
    COALESCE(MIN(CASE WHEN unit IS NULL THEN full_address END), MIN(full_address)) AS address,
    AVG(lat) AS lat,
    AVG(lon) AS lon
  FROM address
  WHERE lat BETWEEN %s AND %s
    AND lon BETWEEN %s AND %s
    AND pid IS NOT NULL
  GROUP BY pid
  LIMIT 500
) b
ORDER BY flags DESC, violations DESC;
