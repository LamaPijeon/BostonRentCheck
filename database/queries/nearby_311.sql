-- 311 complaints within about 150 meters in the last year, counted by
-- category. 0.0014 degrees of latitude and 0.0019 of longitude are
-- each about 150 meters in Boston. Parameters: lat, lat, lon, lon.
SELECT c.category, COUNT(*) AS count
FROM service_request sr
JOIN complaint_category c ON c.type = sr.type
WHERE sr.lat BETWEEN %s - 0.0014 AND %s + 0.0014
  AND sr.lon BETWEEN %s - 0.0019 AND %s + 0.0019
  AND sr.opened >= NOW() - INTERVAL 1 YEAR
GROUP BY c.category
ORDER BY count DESC;
