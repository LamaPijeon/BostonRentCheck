-- BostonRentCheck: check that the build worked
-- Run after build_clean_tables.sql and normalize_3nf.sql,
-- in Workbench or Terminal.

USE boston_rent;

-- Every table should have rows
SELECT 'owner_group' AS table_name, COUNT(*) AS row_count FROM owner_group
UNION ALL SELECT 'owner', COUNT(*) FROM owner
UNION ALL SELECT 'parcel', COUNT(*) FROM parcel
UNION ALL SELECT 'address', COUNT(*) FROM address
UNION ALL SELECT 'complaint_category', COUNT(*) FROM complaint_category
UNION ALL SELECT 'violation_case', COUNT(*) FROM violation_case
UNION ALL SELECT 'violation', COUNT(*) FROM violation
UNION ALL SELECT 'service_request', COUNT(*) FROM service_request
UNION ALL SELECT 'permit', COUNT(*) FROM permit
UNION ALL SELECT 'building_flag', COUNT(*) FROM building_flag;

-- How much got connected
SELECT 'violations matched to an address' AS result,
       ROUND(100 * AVG(c.sam_address_id IS NOT NULL), 1) AS pct
FROM violation v
LEFT JOIN violation_case c ON c.case_no = v.case_no
UNION ALL
SELECT 'permits matched to a parcel', ROUND(100 * AVG(pid IS NOT NULL), 1) FROM permit
UNION ALL
SELECT '311 matched to an address', ROUND(100 * AVG(sam_address_id IS NOT NULL), 1) FROM service_request;

-- Biggest landlords by number of properties
SELECT * FROM v_owner_portfolio ORDER BY parcels DESC LIMIT 10;
