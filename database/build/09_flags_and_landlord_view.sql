SELECT CONCAT(NOW(), '  Step 10 of 10: flags, landlord view, and report') AS progress;

-- =====================================================================
-- 10a. Building flags
-- =====================================================================

-- 3 or more heat, pest, or water complaints in the last 2 years
INSERT INTO building_flag (pid, flag_type, occurrences, last_seen)
SELECT a.pid, CONCAT('repeat_', c.category), COUNT(*), DATE(MAX(sr.opened))
FROM service_request sr
JOIN address a ON a.sam_address_id = sr.sam_address_id
JOIN complaint_category c ON c.type = sr.type
WHERE c.category IN ('heat', 'pests', 'water')
  AND a.pid IS NOT NULL
  AND sr.opened >= NOW() - INTERVAL 2 YEAR
GROUP BY a.pid, c.category
HAVING COUNT(*) >= 3;

-- Any open code violation
INSERT INTO building_flag (pid, flag_type, occurrences, last_seen)
SELECT pid, 'open_violations', COUNT(*), DATE(MAX(status_date))
FROM violation
WHERE status = 'Open' AND pid IS NOT NULL
GROUP BY pid;


-- =====================================================================
-- 10b. Landlord view: each owner group with its properties and problems
-- =====================================================================

CREATE VIEW v_owner_portfolio AS
SELECT
  g.owner_group_id,
  g.mailing_key,
  MIN(o.owner_name)              AS example_owner,
  COUNT(DISTINCT o.owner_id)     AS owner_names,
  COUNT(DISTINCT p.pid)          AS parcels,
  COUNT(DISTINCT v.violation_id) AS violations,
  COUNT(DISTINCT f.pid)          AS flagged_parcels
FROM owner_group g
JOIN owner o              ON o.owner_group_id = g.owner_group_id
JOIN parcel p             ON p.owner_id = o.owner_id
LEFT JOIN violation v     ON v.pid = p.pid
LEFT JOIN building_flag f ON f.pid = p.pid
GROUP BY g.owner_group_id, g.mailing_key;


-- =====================================================================
-- 10c. Quick report
-- =====================================================================

SELECT 'violations matched to an address' AS result,
       ROUND(100 * COUNT(sam_address_id) / COUNT(*), 1) AS pct FROM violation
UNION ALL
SELECT 'permits matched to a parcel', ROUND(100 * COUNT(pid) / COUNT(*), 1) FROM permit
UNION ALL
SELECT '311 matched to an address', ROUND(100 * COUNT(sam_address_id) / COUNT(*), 1) FROM service_request;
