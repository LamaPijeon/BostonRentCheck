-- build the clean tables from the raw ones
-- Each step is its own file in database/build/, and they run in this order.

USE boston_rent;

-- Use the same text collation as the tables, so text comparisons always work
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;

-- Relaxed mode: a bad value (like an unreadable date) becomes NULL
-- instead of stopping the whole script
SET SESSION sql_mode = '';


SOURCE database/build/01_helper_functions.sql
SOURCE database/build/02_create_tables.sql
SOURCE database/build/03_owners_and_parcels.sql
SOURCE database/build/04_addresses.sql
SOURCE database/build/05_complaint_categories.sql
SOURCE database/build/06_violations.sql
SOURCE database/build/07_permits.sql
SOURCE database/build/08_load_311.sql
SOURCE database/build/09_flags_and_landlord_view.sql
SOURCE database/build/10_procedures.sql

SELECT CONCAT(NOW(), '  Done. Checking the results:') AS progress;
SOURCE database/check_build.sql
