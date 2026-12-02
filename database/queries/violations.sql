-- Code violations for one building, newest first. Parameter: pid
-- A violation gets to its building through its case and then the address.

SELECT
  c.case_no,
  c.status,
  DATE_FORMAT(c.status_date, '%%Y-%%m-%%d') AS status_date,
  v.description
FROM address a
JOIN violation_case c ON c.sam_address_id = a.sam_address_id
JOIN violation v ON v.case_no = c.case_no
WHERE a.pid = %s
ORDER BY c.status_date DESC
LIMIT 100;
