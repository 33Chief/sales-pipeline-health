-- checks.sql
-- Every check returns the number of failures. Any failure raises an error.

SET search_path TO sales;

DROP TABLE IF EXISTS check_results;
CREATE TEMP TABLE check_results AS
SELECT 'Every opportunity appears once' AS check_name,
       ABS((SELECT COUNT(*) FROM opportunities) - (SELECT COUNT(*) FROM deals)) AS failures
UNION ALL
SELECT 'No deal is both won and lost', COUNT(*)
FROM (SELECT opp_id FROM stage_history WHERE stage_name LIKE 'Closed%'
      GROUP BY opp_id HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'No stage is dated before the deal was created', COUNT(*)
FROM stage_history h JOIN opportunities o USING (opp_id)
WHERE h.entered_date < o.created_date
UNION ALL
SELECT 'Nothing happens after a deal closes', COUNT(*)
FROM stage_history h JOIN deals d USING (opp_id)
WHERE d.status <> 'Open' AND h.entered_date > d.closed_date
UNION ALL
SELECT 'Won value matches the raw export', COUNT(*)
FROM (
    SELECT (SELECT SUM(amount) FROM deals WHERE status = 'Won') AS a,
           (SELECT SUM(o.amount) FROM opportunities o
            WHERE o.opp_id IN (SELECT opp_id FROM stg_stage_history
                               WHERE stage ILIKE '%won%'))      AS b
) x WHERE a <> b
UNION ALL
-- The forecast for a past date must use only deals that existed by then
SELECT 'Forecast never sees the future', COUNT(*)
FROM forecast('2025-03-31') f JOIN opportunities o USING (opp_id)
WHERE o.created_date > '2025-03-31'
UNION ALL
-- Deals open on a past date must match a separate count from the final data
SELECT 'Past snapshot has the right open deals', ABS(
    (SELECT COUNT(*) FROM forecast('2025-03-31'))
  - (SELECT COUNT(*) FROM deals
     WHERE created_date <= '2025-03-31'
       AND (closed_date IS NULL OR closed_date > '2025-03-31')))
UNION ALL
SELECT 'Forecast covers every open deal', ABS(
    (SELECT COUNT(*) FROM forecast((SELECT as_of FROM report_params)))
  - (SELECT COUNT(*) FROM deals WHERE status = 'Open'));

\echo '--- Checks (failures should all be 0)'
SELECT * FROM check_results;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM check_results WHERE failures > 0) THEN
        RAISE EXCEPTION 'FAILED: see the check results';
    END IF;
    RAISE NOTICE 'ALL CHECKS PASSED';
END $$;
