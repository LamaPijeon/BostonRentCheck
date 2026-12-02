-- Building permits for one building, newest first. Parameter: pid

SELECT
  permit_number,
  work_type,
  DATE_FORMAT(issued_date, '%%Y-%%m-%%d') AS issued_date,
  status
FROM permit
WHERE pid = %s
ORDER BY issued_date DESC
LIMIT 100;
