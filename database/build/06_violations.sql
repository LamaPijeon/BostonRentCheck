SELECT CONCAT(NOW(), '  Step 6 of 10: violations') AS progress;

-- =====================================================================
-- 6. Violations: the city already gives each one a SAM address ID
-- =====================================================================

INSERT INTO violation (case_no, status, status_date, description, sam_address_id, pid)
SELECT
  v.case_no,
  v.status,
  to_datetime(v.status_dttm),
  v.description,
  a.sam_address_id,
  a.pid
FROM raw_violations v
LEFT JOIN address a ON a.sam_address_id = v.sam_id;
