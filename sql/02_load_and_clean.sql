-- 02_load_and_clean.sql
-- Loads the CRM export and cleans the stage history.
-- Run from the repository root so the file paths resolve.

SET search_path TO sales;

\copy reps FROM 'data/reps.csv' WITH (FORMAT csv, HEADER)
\copy accounts FROM 'data/accounts.csv' WITH (FORMAT csv, HEADER)
\copy opportunities FROM 'data/opportunities.csv' WITH (FORMAT csv, HEADER)
\copy stg_stage_history FROM 'data/stage_history.csv' WITH (FORMAT csv, HEADER)
\copy activities FROM 'data/activities.csv' WITH (FORMAT csv, HEADER)
\copy quotas FROM 'data/quotas.csv' WITH (FORMAT csv, HEADER)

\echo '--- DQ. Problems found in the CRM stage history'
SELECT 'Total rows' AS check_name, COUNT(*) AS row_count FROM stg_stage_history
UNION ALL
SELECT 'Inconsistent stage names', COUNT(*)
FROM stg_stage_history h
WHERE NOT EXISTS (SELECT 1 FROM stages s WHERE s.stage_name = h.stage)
UNION ALL
SELECT 'Duplicate rows', COUNT(*) - COUNT(DISTINCT (opp_id, stage, entered_date))
FROM stg_stage_history
UNION ALL
-- Reached Proposal or later with no Demo row
SELECT 'Deals that skipped logging a Demo', COUNT(*)
FROM (
    SELECT opp_id
    FROM stg_stage_history
    GROUP BY opp_id
    HAVING BOOL_OR(TRIM(stage) ILIKE 'proposal') AND NOT BOOL_OR(TRIM(stage) ILIKE 'demo')
) x;

-- " Demo", "DEMO" and "Closed-Won" become standard names, and the primary key
-- plus ON CONFLICT removes repeated rows.
INSERT INTO stage_history (opp_id, stage_name, entered_date)
SELECT opp_id, INITCAP(REPLACE(TRIM(stage), '-', ' ')), entered_date
FROM stg_stage_history
ON CONFLICT DO NOTHING;

ANALYZE;
