-- Owner groups where any owner name contains the search text,
-- biggest first. Parameter: the search text

SELECT
  owner_group_id,
  example_owner,
  mailing_key,
  owner_names,
  parcels,
  violations,
  flagged_parcels
FROM v_owner_portfolio
WHERE owner_group_id IN (
  SELECT owner_group_id
  FROM owner
  WHERE owner_name LIKE CONCAT('%%', %s, '%%')
)
ORDER BY parcels DESC
LIMIT 10;
