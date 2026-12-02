-- Every property in one owner group, with its violation count and
-- whether it has any warning. Worst first. Parameter: owner_group_id.
SELECT
  p.pid,
  p.address_text,
  (SELECT COUNT(*)
     FROM address a
     JOIN violation_case c ON c.sam_address_id = a.sam_address_id
     JOIN violation v      ON v.case_no = c.case_no
    WHERE a.pid = p.pid)                                     AS violations,
  EXISTS (SELECT 1 FROM building_flag f WHERE f.pid = p.pid) AS flagged
FROM owner o
JOIN parcel p ON p.owner_id = o.owner_id
WHERE o.owner_group_id = %s
ORDER BY flagged DESC, violations DESC
LIMIT 200;
