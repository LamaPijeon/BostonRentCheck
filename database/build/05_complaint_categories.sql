SELECT CONCAT(NOW(), '  Step 5 of 10: complaint categories') AS progress;
-- above is just a progress message for the terminal, not a real query

-- =====================================================================
-- 5. Complaint categories (sorted by keywords in the 311 type)
-- =====================================================================

-- the complaint_category table is used to group the 311 requests into 
-- a smaller number of categories, chosen by our team

INSERT IGNORE INTO complaint_category (type, category)
SELECT DISTINCT
  IFNULL(NULLIF(type, ''), 'Unknown'),
  CASE
    WHEN type LIKE '%heat%' THEN 'heat'
    WHEN type LIKE '%rodent%' OR type LIKE '%pest%' OR type LIKE '%bed bug%'
      OR type LIKE '%mice%' OR type LIKE '%roach%' THEN 'pests'
    WHEN type LIKE '%leak%' OR type LIKE '%plumbing%' OR type LIKE '%water%' THEN 'water'
    WHEN type LIKE '%trash%' OR type LIKE '%garbage%' OR type LIKE '%dumpster%'
      OR type LIKE '%recycl%' THEN 'trash'
    WHEN type LIKE '%living condition%' OR type LIKE '%poor condition%'
      OR type LIKE '%unsanitary%' THEN 'housing'
    WHEN type LIKE '%noise%' THEN 'noise'
    ELSE 'other'
  END
FROM raw_311;
