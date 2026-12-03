SELECT CONCAT(NOW(), '  Step 6 of 10: violations') AS progress;
-- above is just a progress message for the terminal, not a real query

-- =====================================================================
-- 6. Violations: the city already gives each one a SAM address ID
-- =====================================================================

-- one row per case (every violation in a case has the same address,
-- status, and date, so MIN just picks that value)
INSERT INTO violation_case (case_no, sam_address_id, status, status_date)
SELECT
  v.case_no,
  MIN(a.sam_address_id),
  MIN(v.status),
  MIN(to_datetime(v.status_dttm))
FROM raw_violations v
LEFT JOIN address a ON a.sam_address_id = v.sam_id
WHERE v.case_no <> ''
GROUP BY v.case_no;

-- then each violation, linked to its case
INSERT INTO violation (case_no, description)
SELECT case_no, description
FROM raw_violations
WHERE case_no <> '';
