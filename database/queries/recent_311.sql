-- 311 complaints from the last year at this building and around it,
-- grouped by category (heat, pests, trash ...).
-- For each category we keep the 4 newest at the building and the 4
-- newest nearby, and the building ones go first.
-- Parameters: pid, lat, lat, lon, lon (same 150 m box as nearby_requests)

WITH nearby AS (
  SELECT
    c.category,
    sr.type,
    sr.opened,
    sr.closed,
    sr.address_text,
    IF(a.pid = %s, 1, 0) AS at_building
  FROM service_request sr
  JOIN complaint_category c ON c.type = sr.type
  LEFT JOIN address a ON a.sam_address_id = sr.sam_address_id
  WHERE sr.lat BETWEEN %s - 0.0014 AND %s + 0.0014
    AND sr.lon BETWEEN %s - 0.0019 AND %s + 0.0019
    AND sr.opened >= NOW() - INTERVAL 1 YEAR
),
ranked AS (
  SELECT
    nearby.*,
    -- 1 for the newest, 2 for the next ... counted separately for the
    -- building and for nearby, inside each category
    ROW_NUMBER() OVER (PARTITION BY category, at_building ORDER BY opened DESC) AS rn,
    COUNT(*) OVER (PARTITION BY category) AS category_total,
    COUNT(CASE WHEN at_building = 1 THEN 1 END) OVER (PARTITION BY category) AS building_total
  FROM nearby
)
SELECT
  category,
  category_total,
  building_total,
  at_building,
  type,
  DATE_FORMAT(opened, '%%Y-%%m-%%d') AS opened,
  DATEDIFF(closed, opened) AS days_to_close,
  SUBSTRING_INDEX(address_text, '  ', 1) AS address_text   -- cut off the city and zip
FROM ranked
WHERE rn <= 4
ORDER BY
  category = 'other',     -- other (abandoned bikes and such) goes last
  building_total DESC,
  category_total DESC,
  category,
  at_building DESC,
  opened DESC;
