-- Warnings for one building. Parameter: pid

SELECT flag_type, occurrences, DATE_FORMAT(last_seen, '%%Y-%%m-%%d') AS last_seen
FROM building_flag
WHERE pid = %s
ORDER BY last_seen DESC;
