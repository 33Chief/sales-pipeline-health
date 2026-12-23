-- 03_views.sql
-- Shared definitions, so every query counts deals the same way.

SET search_path TO sales;

-- One row per deal, as it stood on any date you choose.
-- Only events on or before that date are used, which lets the forecast be
-- tested against the past without seeing the future.
CREATE FUNCTION deals_as_of(p_date DATE)
RETURNS TABLE (
    opp_id INT, rep_id INT, segment TEXT, source TEXT, created_date DATE,
    amount NUMERIC, expected_close_date DATE, status TEXT, closed_date DATE,
    furthest_stage INT, proposal_date DATE, last_activity DATE
)
LANGUAGE sql STABLE AS $$
    WITH progress AS (
        SELECT h.opp_id,
               -- Highest open stage reached. This handles skipped stages and
               -- deals that moved backward.
               MAX(s.stage_order) FILTER (WHERE s.stage_order <= 5)          AS furthest_stage,
               MIN(h.entered_date) FILTER (WHERE h.stage_name = 'Proposal')  AS proposal_date,
               MAX(h.stage_name)   FILTER (WHERE s.stage_order >= 6)         AS closed_stage,
               MAX(h.entered_date) FILTER (WHERE s.stage_order >= 6)         AS closed_date
        FROM sales.stage_history h
        JOIN sales.stages s USING (stage_name)
        WHERE h.entered_date <= p_date
        GROUP BY h.opp_id
    ),
    touches AS (
        SELECT opp_id, MAX(activity_date) AS last_activity
        FROM sales.activities
        WHERE activity_date <= p_date
        GROUP BY opp_id
    )
    SELECT o.opp_id, o.rep_id, a.segment, o.source, o.created_date,
           o.amount, o.expected_close_date,
           CASE p.closed_stage WHEN 'Closed Won' THEN 'Won'
                               WHEN 'Closed Lost' THEN 'Lost'
                               ELSE 'Open' END,
           p.closed_date,
           CASE WHEN p.closed_stage = 'Closed Won' THEN 6 ELSE p.furthest_stage END,
           p.proposal_date,
           COALESCE(t.last_activity, o.created_date)
    FROM sales.opportunities o
    JOIN sales.accounts a USING (account_id)
    JOIN progress p       USING (opp_id)
    LEFT JOIN touches t   USING (opp_id)
$$;

-- Deals as of the snapshot date.
-- is_mature marks deals created at least 180 days ago. Newer deals are left out
-- of win rates because many have not had time to finish.
CREATE MATERIALIZED VIEW deals AS
SELECT d.*,
       d.created_date <= p.as_of - 180 AS is_mature,
       (SELECT MIN(a.activity_date)
        FROM activities a
        WHERE a.opp_id = d.opp_id
          AND a.activity_date > d.proposal_date) - d.proposal_date AS days_to_follow_up
FROM report_params p
CROSS JOIN LATERAL deals_as_of(p.as_of) d;

CREATE UNIQUE INDEX ux_deals ON deals (opp_id);

-- Expected value of the open pipeline on any date.
-- The win chance for each stage and segment comes only from deals that had
-- already closed by that date. Deals with no activity in 45 days count as zero.
CREATE FUNCTION forecast(p_date DATE)
RETURNS TABLE (
    opp_id INT, furthest_stage INT, amount NUMERIC, is_quiet BOOLEAN,
    win_chance NUMERIC, expected_value NUMERIC
)
LANGUAGE sql STABLE AS $$
    WITH snapshot AS MATERIALIZED (
        SELECT * FROM sales.deals_as_of(p_date)
    ),
    chances AS (
        SELECT s.stage_order,
               d.segment,
               AVG((d.status = 'Won')::int) AS win_chance
        FROM sales.stages s
        JOIN snapshot d ON d.furthest_stage >= s.stage_order AND d.status <> 'Open'
        WHERE s.stage_order <= 5
        GROUP BY s.stage_order, d.segment
    )
    SELECT d.opp_id,
           d.furthest_stage,
           d.amount,
           p_date - d.last_activity > 45,
           ROUND(c.win_chance, 4),
           CASE WHEN p_date - d.last_activity > 45 THEN 0
                ELSE ROUND(d.amount * c.win_chance, 2) END
    FROM snapshot d
    JOIN chances c ON c.stage_order = d.furthest_stage AND c.segment = d.segment
    WHERE d.status = 'Open'
$$;
