SELECT CONCAT(NOW(), '  Step 7 of 10: permits') AS progress;
-- above is just a progress message for the terminal, not a real query

-- =====================================================================
-- 7. Permits: the city already gives each one a parcel ID
-- =====================================================================

INSERT INTO permit (permit_number, pid, work_type, description, valuation, issued_date, status)
SELECT
  r.permitnumber,
  p.pid,
  r.permittypedescr,
  r.description,
  to_number(r.declared_valuation),
  to_datetime(r.issued_date),
  r.status
FROM raw_permits r
LEFT JOIN parcel p ON p.pid = r.parcel_id;
