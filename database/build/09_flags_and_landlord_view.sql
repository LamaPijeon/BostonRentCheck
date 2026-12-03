SELECT CONCAT(NOW(), '  Step 9 of 10: flags and landlord view') AS progress;
-- above is just a progress message for the terminal, not a real query

-- =====================================================================
-- 9a. Building flags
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

-- Any open code violation (a violation reaches its building through
-- its case and then the address)
INSERT INTO building_flag (pid, flag_type, occurrences, last_seen)
SELECT a.pid, 'open_violations', COUNT(*), DATE(MAX(vc.status_date))
FROM violation_case vc
JOIN violation v ON v.case_no = vc.case_no
JOIN address a   ON a.sam_address_id = vc.sam_address_id
WHERE vc.status = 'Open'
  AND a.pid IS NOT NULL
GROUP BY a.pid;


-- =====================================================================
-- 9b. Landlord view: each owner group with its properties and problems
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
JOIN owner o               ON o.owner_group_id = g.owner_group_id
JOIN parcel p              ON p.owner_id = o.owner_id
LEFT JOIN address a        ON a.pid = p.pid
LEFT JOIN violation_case c ON c.sam_address_id = a.sam_address_id
LEFT JOIN violation v      ON v.case_no = c.case_no
LEFT JOIN building_flag f  ON f.pid = p.pid
GROUP BY g.owner_group_id, g.mailing_key;
