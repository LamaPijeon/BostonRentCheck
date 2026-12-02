-- =====================================================================
-- BostonRentCheck: indexes the website needs to be fast
--
-- Run from the project folder, after normalize_3nf.sql:
--   mysql -u root -p boston_rent < database/add_indexes.sql
--
-- Foreign keys already have indexes, so this only adds the ones the
-- backend queries search on that are not foreign keys.
-- If you run it twice you get Duplicate key name errors, which are fine.
-- =====================================================================

USE boston_rent;

-- The map asks for every address inside a box of lat and lon
CREATE INDEX idx_address_lat_lon ON address (lat, lon);

-- Address search matches the cleaned street name and then the number
CREATE INDEX idx_address_street_num ON address (street, num_from, num_to);

-- Nearby 311 complaints are found by a box of lat and lon
CREATE INDEX idx_request_lat_lon ON service_request (lat, lon);
