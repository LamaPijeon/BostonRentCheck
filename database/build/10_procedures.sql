SELECT CONCAT(NOW(), '  Step 10 of 10: stored procedures') AS progress;
-- above is just a progress message for the terminal, not a real query

-- =====================================================================
-- 10. Stored procedures for the address search
-- The backend runs CALL building_report(...) for every address search.
--
-- Changed this file? Rerun just this step, no full rebuild needed:
--   mysql -u root -p boston_rent < database/build/10_procedures.sql
-- =====================================================================

DROP PROCEDURE IF EXISTS building_report;
DROP PROCEDURE IF EXISTS building_311;

DELIMITER //

-- ---------------------------------------------------------------------
-- building_report: everything we know about one typed address
--   CALL building_report('124 Commonwealth Ave');
--
-- Sends back 6 result sets, in this order:
--   1. the building and its owner
--   2. warnings
--   3. code violations
--   4. permits
--   5. recent 311 complaints by category  (from building_311)
--   6. 311 dots for the map               (from building_311)
-- If no building matches, it raises an error instead.
-- ---------------------------------------------------------------------

CREATE PROCEDURE building_report
(
  IN address_param VARCHAR(255)
)
BEGIN
  DECLARE number_var  INT;
  DECLARE street_var  VARCHAR(255);
  DECLARE pid_var     VARCHAR(20);
  DECLARE address_var VARCHAR(255);
  DECLARE lat_var     DOUBLE;
  DECLARE lon_var     DOUBLE;
  DECLARE message     VARCHAR(255);

  -- split the typed address into the number and the street
  -- example: 151 Tremont St 27-D  becomes  151  and  Tremont St 27-D
  SET number_var = CAST(REGEXP_SUBSTR(address_param, '^[0-9]+') AS UNSIGNED);
  SET street_var = TRIM(REGEXP_REPLACE(address_param, '^[0-9]+[A-Za-z]?(-[0-9]+[A-Za-z]?)? *', ''));

  -- drop a unit at the end (a last word with a digit, like 27-D), then
  -- clean the street name the same way the build did: TREMONT ST
  SET street_var = clean_street(REGEXP_REPLACE(street_var, ' [A-Za-z0-9-]*[0-9][A-Za-z0-9-]*$', ''));

  -- find the address. A range like 6-10 A St also matches 8 A St.
  -- Best match first: the whole building before single units, then the
  -- smallest range (151 Tremont St before 151-162 Tremont St)
  SELECT pid, full_address, lat, lon
  INTO pid_var, address_var, lat_var, lon_var
  FROM address
  WHERE street = street_var
    AND number_var BETWEEN num_from AND num_to
    AND pid IS NOT NULL
  ORDER BY unit IS NOT NULL, num_to - num_from
  LIMIT 1;

  IF pid_var IS NULL THEN
    SELECT CONCAT('No building found for ', address_param) INTO message;
    SIGNAL SQLSTATE 'HY000' SET MESSAGE_TEXT = message;
  END IF;

  -- 1. the building and its owner
  SELECT p.pid, address_var AS address, lat_var AS lat, lon_var AS lon,
         o.owner_name, p.land_use, p.year_built
  FROM parcel p
  LEFT JOIN owner o ON o.owner_id = p.owner_id
  WHERE p.pid = pid_var;

  -- 2. warnings
  SELECT flag_type, occurrences, DATE_FORMAT(last_seen, '%Y-%m-%d') AS last_seen
  FROM building_flag
  WHERE pid = pid_var
  ORDER BY last_seen DESC;

  -- 3. code violations, newest first (a violation reaches the building
  --    through its case and then the address)
  SELECT vc.case_no, vc.status, DATE_FORMAT(vc.status_date, '%Y-%m-%d') AS status_date,
         v.description
  FROM address a
  JOIN violation_case vc ON vc.sam_address_id = a.sam_address_id
  JOIN violation v       ON v.case_no = vc.case_no
  WHERE a.pid = pid_var
  ORDER BY vc.status_date DESC
  LIMIT 100;

  -- 4. building permits, newest first
  SELECT permit_number, work_type, DATE_FORMAT(issued_date, '%Y-%m-%d') AS issued_date, status
  FROM permit
  WHERE pid = pid_var
  ORDER BY issued_date DESC
  LIMIT 100;

  -- 5 and 6. 311 complaints at and around the building
  CALL building_311(pid_var, lat_var, lon_var);
END //

-- ---------------------------------------------------------------------
-- building_311: 311 complaints from the last year within 150 m
-- The BETWEEN box (0.0014 degrees of lat and 0.0019 of lon, both about
-- 150 m here) is a quick first cut that can use the lat/lon index.
-- ST_Distance_Sphere then keeps only complaints truly within 150 m,
-- so the area is a circle instead of a square.
-- ---------------------------------------------------------------------

CREATE PROCEDURE building_311
(
  IN pid_param VARCHAR(20),
  IN lat_param DOUBLE,
  IN lon_param DOUBLE
)
BEGIN
  -- 5. by category (heat, pests, trash ...), keeping the 4 newest at the
  --    building and the 4 newest nearby in each category
  WITH nearby AS (
    SELECT c.category, sr.type, sr.opened, sr.closed, sr.address_text,
           IF(a.pid = pid_param, 1, 0) AS at_building
    FROM service_request sr
    JOIN complaint_category c ON c.type = sr.type
    LEFT JOIN address a       ON a.sam_address_id = sr.sam_address_id
    WHERE sr.lat BETWEEN lat_param - 0.0014 AND lat_param + 0.0014
      AND sr.lon BETWEEN lon_param - 0.0019 AND lon_param + 0.0019
      AND ST_Distance_Sphere(POINT(sr.lon, sr.lat), POINT(lon_param, lat_param)) <= 150
      AND sr.opened >= NOW() - INTERVAL 1 YEAR
  ),
  ranked AS (
    SELECT nearby.*,
           -- 1 for the newest, 2 for the next ... counted separately for
           -- the building and for nearby, inside each category
           ROW_NUMBER() OVER (PARTITION BY category, at_building ORDER BY opened DESC) AS rn,
           COUNT(*) OVER (PARTITION BY category) AS category_total,
           COUNT(CASE WHEN at_building = 1 THEN 1 END) OVER (PARTITION BY category) AS building_total
    FROM nearby
  )
  SELECT category, category_total, building_total, at_building, type,
         DATE_FORMAT(opened, '%Y-%m-%d') AS opened,
         DATEDIFF(closed, opened) AS days_to_close,
         SUBSTRING_INDEX(address_text, '  ', 1) AS address_text   -- cut off the city and zip
  FROM ranked
  WHERE rn <= 4
  ORDER BY category = 'other',   -- other (abandoned bikes and such) goes last
           building_total DESC, category_total DESC, category,
           at_building DESC, opened DESC;

  -- 6. one dot per complaint for the map, newest first
  SELECT type, DATE_FORMAT(opened, '%Y-%m-%d') AS opened, lat, lon
  FROM service_request
  WHERE lat BETWEEN lat_param - 0.0014 AND lat_param + 0.0014
    AND lon BETWEEN lon_param - 0.0019 AND lon_param + 0.0019
    AND ST_Distance_Sphere(POINT(lon, lat), POINT(lon_param, lat_param)) <= 150
    AND opened >= NOW() - INTERVAL 1 YEAR
  ORDER BY opened DESC
  LIMIT 200;
END //

DELIMITER ;