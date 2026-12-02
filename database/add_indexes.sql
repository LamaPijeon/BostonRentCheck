USE boston_rent;

-- The map asks for every address inside a box of lat and lon
CREATE INDEX idx_address_lat_lon ON address (lat, lon);

-- Address search matches the cleaned street name and then the number
CREATE INDEX idx_address_street_num ON address (street, num_from, num_to);

-- Nearby 311 complaints are found by a box of lat and lon
CREATE INDEX idx_request_lat_lon ON service_request (lat, lon);
