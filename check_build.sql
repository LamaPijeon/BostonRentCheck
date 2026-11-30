-- =====================================================================
-- BostonRentCheck: check that the build worked
-- Run any time after build_clean_tables.sql, in Workbench or Terminal.
-- =====================================================================

USE boston_rent;

-- 1. Raw tables loaded (none should be 0)
SELECT 'raw_property_assessment' AS table_name, COUNT(*) AS row_count FROM raw_property_assessment
UNION ALL SELECT 'raw_violations', COUNT(*) FROM raw_violations
UNION ALL SELECT 'raw_permits', COUNT(*) FROM raw_permits
UNION ALL SELECT 'raw_sam_addresses', COUNT(*) FROM raw_sam_addresses
UNION ALL SELECT 'raw_311', COUNT(*) FROM raw_311;

-- 2. Clean tables built (none should be 0)
SELECT 'owner_group' AS table_name, COUNT(*) AS row_count FROM owner_group
UNION ALL SELECT 'owner', COUNT(*) FROM owner
UNION ALL SELECT 'parcel', COUNT(*) FROM parcel
UNION ALL SELECT 'address', COUNT(*) FROM address
UNION ALL SELECT 'complaint_category', COUNT(*) FROM complaint_category
UNION ALL SELECT 'violation', COUNT(*) FROM violation
UNION ALL SELECT 'service_request', COUNT(*) FROM service_request
UNION ALL SELECT 'permit', COUNT(*) FROM permit
UNION ALL SELECT 'building_flag', COUNT(*) FROM building_flag;

-- 3. The build finished all the way (should return no rows)
SHOW TABLES LIKE 'tmp_match%';

-- 4. Match rates (most rows should be sam_id, address, or parcel_id)
SELECT 'violation' AS table_name, match_method, COUNT(*) AS row_count,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct
FROM violation GROUP BY match_method
UNION ALL
SELECT 'service_request', match_method, COUNT(*),
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)
FROM service_request GROUP BY match_method
UNION ALL
SELECT 'permit', match_method, COUNT(*),
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)
FROM permit GROUP BY match_method;

-- 5. The landlord view works
SELECT * FROM v_owner_portfolio ORDER BY parcels DESC LIMIT 10;
