-- The same nearby 311 complaints one by one, for dots on the map.
-- Parameters: lat, lat, lon, lon.
SELECT sr.type, DATE_FORMAT(sr.opened, '%%Y-%%m-%%d') AS opened, sr.lat, sr.lon
FROM service_request sr
WHERE sr.lat BETWEEN %s - 0.0014 AND %s + 0.0014
  AND sr.lon BETWEEN %s - 0.0019 AND %s + 0.0019
  AND sr.opened >= NOW() - INTERVAL 1 YEAR
ORDER BY ˜sr.opened DESC
LIMIT 200;
