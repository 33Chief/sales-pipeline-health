-- 04_analysis.sql
-- Each query answers one business question.
-- Win rates use mature deals that are finished (won or lost).

SET search_path TO sales;

\echo '--- Q1. What does the business look like by segment?'
SELECT COALESCE(segment, 'All')                                       AS segment,
       COUNT(*)                                                       AS finished_deals,
       ROUND(100.0 * AVG((status = 'Won')::int), 1)                   AS win_rate_pct,
       ROUND(AVG(amount) FILTER (WHERE status = 'Won'))               AS avg_won_deal,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY closed_date - created_date)
           FILTER (WHERE status = 'Won')                              AS median_days_to_win,
       SUM(amount) FILTER (WHERE status = 'Won')                      AS won_value
FROM deals
WHERE is_mature AND status <> 'Open'
GROUP BY ROLLUP (segment)
ORDER BY GROUPING(segment), won_value;

\echo '--- Q2. Where do deals die?'
WITH funnel AS (
    SELECT s.stage_order,
           s.stage_name,
           COUNT(*)                                                   AS reached,
           COUNT(*) FILTER (WHERE d.furthest_stage > s.stage_order)   AS advanced,
           SUM(d.amount) FILTER (WHERE d.furthest_stage = s.stage_order) AS value_lost
    FROM stages s
    JOIN deals d ON d.furthest_stage >= s.stage_order
    WHERE s.stage_order <= 5 AND d.is_mature AND d.status <> 'Open'
    GROUP BY s.stage_order, s.stage_name
)
SELECT stage_name,
       reached,
       advanced,
       ROUND(100.0 * advanced / reached, 1)                           AS advance_pct,
       ROUND(100.0 * reached / FIRST_VALUE(reached) OVER (ORDER BY stage_order), 1) AS pct_of_all_deals,
       value_lost,
       RANK() OVER (ORDER BY 1.0 * advanced / reached)                AS weakest_rank
FROM funnel
ORDER BY stage_order;

\echo '--- Q3. Does fast follow-up after a proposal help?'
WITH proposals AS (
    SELECT segment,
           status,
           amount,
           CASE WHEN days_to_follow_up <= 3 THEN '1. Within 3 days'
                WHEN days_to_follow_up <= 7 THEN '2. 4 to 7 days'
                ELSE                             '3. Over 7 days or never' END AS follow_up
    FROM deals
    WHERE proposal_date IS NOT NULL AND is_mature AND status <> 'Open'
)
SELECT follow_up,
       COUNT(*)                                                       AS proposals,
       ROUND(100.0 * AVG((status = 'Won')::int), 1)                   AS win_pct,
       ROUND(100.0 * AVG((status = 'Won')::int) FILTER (WHERE segment = 'SMB'), 1)        AS smb_pct,
       ROUND(100.0 * AVG((status = 'Won')::int) FILTER (WHERE segment = 'Mid-Market'), 1) AS mid_market_pct,
       ROUND(100.0 * AVG((status = 'Won')::int) FILTER (WHERE segment = 'Enterprise'), 1) AS enterprise_pct
FROM proposals
GROUP BY follow_up
ORDER BY follow_up;

\echo '--- Q3b. What could faster follow-up be worth?'
-- Applies the "within 3 days" win rate for each segment to the slower deals.
-- This is an upper estimate: it assumes speed causes the wins.
WITH proposals AS (
    SELECT segment, amount, status = 'Won' AS is_won, COALESCE(days_to_follow_up, 999) <= 3 AS is_fast
    FROM deals
    WHERE proposal_date IS NOT NULL AND is_mature AND status <> 'Open'
),
fast_rate AS (
    SELECT segment, AVG(is_won::int) AS rate FROM proposals WHERE is_fast GROUP BY segment
)
SELECT COUNT(*)                                                       AS slower_proposals,
       COUNT(*) FILTER (WHERE is_won)                                 AS wins_now,
       ROUND(SUM(f.rate))                                             AS wins_at_fast_rate,
       ROUND(SUM(p.amount * f.rate) - SUM(p.amount) FILTER (WHERE is_won)) AS added_value
FROM proposals p
JOIN fast_rate f USING (segment)
WHERE NOT p.is_fast;

\echo '--- Q4. Which lead sources are worth the effort?'
SELECT source,
       COUNT(*)                                                       AS finished_deals,
       ROUND(100.0 * AVG((status = 'Won')::int), 1)                   AS win_rate_pct,
       ROUND(SUM(amount) FILTER (WHERE status = 'Won') / COUNT(*))    AS won_value_per_deal,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)             AS pct_of_deals,
       ROUND(100.0 * SUM(amount) FILTER (WHERE status = 'Won')
             / SUM(SUM(amount) FILTER (WHERE status = 'Won')) OVER (), 1) AS pct_of_won_value
FROM deals
WHERE is_mature AND status <> 'Open'
GROUP BY source
ORDER BY win_rate_pct DESC;

\echo '--- Q5. Which reps are losing deals at a specific stage?'
-- Compares each rep with the team average for the same stage, segment, and
-- source, so nobody is penalized for harder leads. With 40 reps and 5 stages
-- there are 200 comparisons, so the cutoff is strict (z-score of -3).
WITH steps AS (
    SELECT d.rep_id,
           s.stage_name,
           (d.furthest_stage > s.stage_order)::int                    AS advanced,
           AVG((d.furthest_stage > s.stage_order)::int)
               OVER (PARTITION BY s.stage_name, d.segment, d.source)  AS expected
    FROM deals d
    JOIN stages s ON d.furthest_stage >= s.stage_order AND s.stage_order <= 5
    WHERE d.is_mature AND d.status <> 'Open'
),
scored AS (
    SELECT rep_id,
           stage_name,
           COUNT(*)                                                   AS deals_at_stage,
           AVG(advanced)                                              AS rep_rate,
           AVG(expected)                                              AS expected_rate,
           (SUM(advanced) - SUM(expected))
               / SQRT(SUM(expected * (1 - expected)))                 AS z_score
    FROM steps
    GROUP BY rep_id, stage_name
)
SELECT r.rep_name,
       c.stage_name,
       c.deals_at_stage,
       ROUND(100.0 * c.rep_rate, 1)                                   AS rep_advance_pct,
       ROUND(100.0 * c.expected_rate, 1)                              AS expected_pct,
       ROUND(c.z_score, 2)                                            AS z_score
FROM scored c
JOIN reps r USING (rep_id)
WHERE c.z_score <= -3
ORDER BY c.z_score;

\echo '--- Q6. Which reps are slowest to follow up on proposals?'
WITH speed AS (
    SELECT rep_id,
           COUNT(*)                                                   AS proposals,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_to_follow_up) AS median_days,
           100.0 * AVG((COALESCE(days_to_follow_up, 999) > 7)::int)   AS late_pct
    FROM deals
    WHERE proposal_date IS NOT NULL AND is_mature AND status <> 'Open'
    GROUP BY rep_id
)
SELECT r.rep_name,
       s.proposals,
       s.median_days,
       ROUND(s.late_pct, 1)                                           AS over_7_days_or_never_pct,
       ROUND(AVG(s.late_pct) OVER (), 1)                              AS team_avg_pct,
       DENSE_RANK() OVER (ORDER BY s.late_pct DESC)                   AS slowest_rank
FROM speed s
JOIN reps r USING (rep_id)
ORDER BY s.late_pct DESC
LIMIT 5;

\echo '--- Q7. Are we hitting quota, and is it improving?'
WITH bookings AS (
    SELECT DATE_TRUNC('quarter', closed_date)::date AS quarter_start, rep_id, SUM(amount) AS booked
    FROM deals
    WHERE status = 'Won'
    GROUP BY 1, 2
),
quarters AS (
    SELECT q.quarter_start,
           SUM(COALESCE(b.booked, 0))                                 AS booked,
           SUM(q.quota)                                               AS quota,
           COUNT(*) FILTER (WHERE b.booked >= q.quota)                AS reps_at_quota
    FROM quotas q
    LEFT JOIN bookings b USING (rep_id, quarter_start)
    WHERE q.quarter_start < DATE '2026-01-01'
    GROUP BY q.quarter_start
)
SELECT quarter_start,
       booked,
       quota,
       ROUND(100.0 * booked / quota, 1)                               AS attainment_pct,
       ROUND(100.0 * (booked / LAG(booked) OVER (ORDER BY quarter_start) - 1), 1) AS change_pct,
       reps_at_quota
FROM quarters
ORDER BY quarter_start;

\echo '--- Q8. How much of the open pipeline is real?'
WITH open_deals AS (
    SELECT d.amount,
           p.as_of - d.last_activity > 45    AS is_quiet,
           d.expected_close_date < p.as_of   AS is_overdue
    FROM deals d
    CROSS JOIN report_params p
    WHERE d.status = 'Open'
)
SELECT CASE WHEN is_quiet AND is_overdue THEN '1. Quiet 45+ days and past close date'
            WHEN is_quiet                THEN '2. Quiet 45+ days'
            WHEN is_overdue              THEN '3. Active, past close date'
            ELSE                              '4. Healthy' END        AS condition,
       COUNT(*)                                                       AS deals,
       SUM(amount)                                                    AS value,
       ROUND(100.0 * SUM(amount) / SUM(SUM(amount)) OVER (), 1)       AS pct_of_pipeline
FROM open_deals
GROUP BY 1
ORDER BY 1;

\echo '--- Q9. What is the open pipeline really worth?'
SELECT s.stage_name,
       COUNT(*)                                                       AS open_deals,
       SUM(f.amount)                                                  AS listed_value,
       COUNT(*) FILTER (WHERE f.is_quiet)                             AS quiet_deals,
       SUM(f.expected_value)                                          AS expected_value
FROM report_params p
CROSS JOIN LATERAL forecast(p.as_of) f
JOIN stages s ON s.stage_order = f.furthest_stage
GROUP BY ROLLUP ((s.stage_order, s.stage_name))
ORDER BY s.stage_order NULLS LAST;

\echo '--- Q10. Can we trust the forecast? Test it against the past'
-- Forecast from four past dates using only what was known then, then compare
-- with the value of those same deals that was later won.
SELECT t.forecast_date,
       COUNT(*)                                                       AS open_deals,
       SUM(f.amount)                                                  AS listed_value,
       ROUND(SUM(f.expected_value))                                   AS forecast,
       SUM(f.amount) FILTER (WHERE d.status = 'Won')                  AS actually_won,
       ROUND(100.0 * (SUM(f.expected_value)
             / SUM(f.amount) FILTER (WHERE d.status = 'Won') - 1), 1) AS forecast_error_pct
FROM (VALUES (DATE '2024-09-30'), (DATE '2024-12-31'),
             (DATE '2025-03-31'), (DATE '2025-06-30')) AS t (forecast_date)
CROSS JOIN LATERAL forecast(t.forecast_date) f
JOIN deals d USING (opp_id)
GROUP BY t.forecast_date
ORDER BY t.forecast_date;
