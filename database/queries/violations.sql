-- Code violations for one building, newest first. Parameter: pid

SELECT
  vc.case_no,
  vc.status,
  DATE_FORMAT(vc.status_date, '%%Y-%%m-%%d') AS status_date,
  v.description
FROM address a
JOIN violation_case vc ON vc.sam_address_id = a.sam_address_id
JOIN violation v ON v.case_no = vc.case_no
WHERE a.pid = %s
ORDER BY vc.status_date DESC
LIMIT 100;
