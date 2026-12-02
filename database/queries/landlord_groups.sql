-- Owner groups with any owner name containing the search text,
-- biggest portfolios first. Uses the landlord view from the build.
-- Parameter: the search text.
SELECT
  v.owner_group_id,
  v.example_owner,
  v.mailing_key,
  v.owner_names,
  v.parcels,
  v.violations,
  v.flagged_parcels
FROM v_owner_portfolio v
WHERE v.owner_group_id IN (
  SELECT o.owner_group_id
  FROM owner o
  WHERE o.owner_name LIKE CONCAT('%%', UPPER(%s), '%%')
)
ORDER BY v.parcels DESC
LIMIT 10;
