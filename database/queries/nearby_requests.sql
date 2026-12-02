-- 311 complaints from the last year within about 150 meters, for the
-- small dots on the map. Parameters: lat, lat, lon, lon
-- (0.0014 degrees of lat and 0.0019 of lon are both about 150 m in Boston)

SELECT type, DATE_FORMAT(opened, '%%Y-%%m-%%d') AS opened, lat, lon
FROM service_request
WHERE lat BETWEEN %s - 0.0014 AND %s + 0.0014
  AND lon BETWEEN %s - 0.0019 AND %s + 0.0019
  AND opened >= NOW() - INTERVAL 1 YEAR
ORDER BY opened DESC
LIMIT 200;
