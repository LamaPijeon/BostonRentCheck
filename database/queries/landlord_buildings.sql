-- Every building in one owner group with its number of violations and
-- whether it has a warning, worst first. Parameter: owner_group_id

-- the buildings this owner group owns
WITH buildings AS (
  SELECT p.pid, p.address_text
  FROM owner o
  JOIN parcel p ON p.owner_id = o.owner_id
  WHERE o.owner_group_id = %s
),

-- violations per building (a violation reaches its building through
-- its case and then the address)
violation_counts AS (
  SELECT a.pid, COUNT(*) AS violations
  FROM buildings b
  JOIN address a        ON a.pid = b.pid
  JOIN violation_case c ON c.sam_address_id = a.sam_address_id
  JOIN violation v      ON v.case_no = c.case_no
  GROUP BY a.pid
)

-- buildings with no violations get 0 instead of NULL
SELECT
  b.pid,
  b.address_text,
  COALESCE(vc.violations, 0) AS violations,
  EXISTS (SELECT 1 FROM building_flag f WHERE f.pid = b.pid) AS flagged
FROM buildings b
LEFT JOIN violation_counts vc ON vc.pid = b.pid
ORDER BY flagged DESC, violations DESC
LIMIT 200;
