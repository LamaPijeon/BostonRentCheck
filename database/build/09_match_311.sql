SELECT CONCAT(NOW(), '  Step 9 of 10: matching 311 to addresses (slow)') AS progress;

UPDATE service_request sr
JOIN address a
  ON a.street = sr.street
 AND a.zip = sr.zip
 AND sr.house_number BETWEEN a.num_from AND a.num_to
SET sr.sam_address_id = a.sam_address_id
WHERE a.unit IS NULL;
