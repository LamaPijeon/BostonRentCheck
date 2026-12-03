-- BostonRentCheck: check that the build worked
-- build_clean_tables.sql runs this at the end. To run it again by itself,
-- in Workbench or in Terminal from the project folder:
--   mysql -u root -p boston_rent < database/check_build.sql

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

-- Dates should be close to 100. If one is 0, the date parsing broke
SELECT '311 requests with an opened date' AS result,
       ROUND(100 * AVG(opened IS NOT NULL), 1) AS pct FROM service_request
UNION ALL
SELECT 'permits with an issued date', ROUND(100 * AVG(issued_date IS NOT NULL), 1) FROM permit
UNION ALL
SELECT 'violation cases with a status date', ROUND(100 * AVG(status_date IS NOT NULL), 1) FROM violation_case;

-- Biggest landlords by number of properties
SELECT * FROM v_owner_portfolio ORDER BY parcels DESC LIMIT 10;
