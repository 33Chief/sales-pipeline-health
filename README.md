# Sales Pipeline Health (PostgreSQL)

**Business question:** Where do deals die, which reps need support, and how much of the pipeline is real?

I analyzed 9,000 sales opportunities and about 31,000 stage changes in SQL to find where revenue is lost and to build a forecast that is tested against the past.

> The company and data are fictional. [A script](data/generate_data.py) generates the CRM export and plants the patterns. The findings show the method, not results from a real employer.

## Key findings

| Finding | Evidence |
|---|---|
| **Deals die at the proposal stage** | Only 59.4% of proposals move forward, the lowest rate of any stage. That is $18.9M in lost deals. |
| **Fast follow-up goes with more wins** | Proposals followed up within 3 days win 61.6% of the time. After 7 days, or never, it is 27.4%. |
| **The open pipeline is overstated** | It lists $17.0M, but the expected value is $4.0M. Deals worth $4.7M have had no activity in over 45 days. |
| **Events bring in weak leads** | Events are 18.8% of deals but 10.5% of won value. Referrals win at more than twice the rate. |
| **Four reps need specific coaching** | Two lose deals at the demo stage, and two are slow to follow up on proposals. |

## Recommendations

1. **Set a 3-day follow-up rule for proposals, and pilot it first.** If speed causes the wins, it could add up to $5.6M over 18 months. The data shows a link, not proof, so test it with one team.
2. **Coach four reps on one skill each:** demos for two, follow-up for two.
3. **Close or revive the 197 quiet deals** so the pipeline can be trusted.
4. **Move some event budget to referrals,** and compare cost per win first. This data has no cost figures.

## Pipeline funnel

| Stage | Deals reached | Moved forward | Rate | Value lost |
|---|---:|---:|---:|---:|
| Prospecting | 6,606 | 4,131 | 62.5% | $58.1M |
| Qualified | 4,131 | 2,923 | 70.8% | $26.1M |
| Demo | 2,923 | 2,116 | 72.4% | $17.8M |
| **Proposal** | **2,116** | **1,257** | **59.4%** | **$18.9M** |
| Negotiation | 1,257 | 1,019 | 81.1% | $5.9M |

Prospecting loses more value in total, but many of those leads were never qualified.

## Selected SQL

**Rebuilding the past.** `deals_as_of(date)` shows every deal as it stood on any day, using only what was known then. That makes it possible to test the forecast honestly.

```sql
SELECT h.opp_id,
       MAX(s.stage_order) FILTER (WHERE s.stage_order <= 5)         AS furthest_stage,
       MIN(h.entered_date) FILTER (WHERE h.stage_name = 'Proposal') AS proposal_date
FROM stage_history h
JOIN stages s USING (stage_name)
WHERE h.entered_date <= p_date
GROUP BY h.opp_id;
```

**Testing the forecast against the past**

| Forecast date | Listed pipeline | Forecast | Actually won | Error |
|---|---:|---:|---:|---:|
| Sep 30, 2024 | $15.3M | $4.1M | $5.1M | -20.2% |
| Dec 31, 2024 | $15.1M | $3.9M | $4.5M | -13.1% |
| Mar 31, 2025 | $15.4M | $4.3M | $4.4M | -3.4% |
| Jun 30, 2025 | $16.3M | $4.3M | $4.6M | -7.9% |

The forecast runs 3% to 20% low, so it is cautious. The listed pipeline was about three to three and a half times what was actually won.

**A fair way to compare reps.** Ranking reps by total wins pointed to the wrong people, because about 150 deals each is too few to separate skill from luck. The final query compares each rep with the team average for the same stage, segment, and lead source, and uses a strict cutoff for 200 comparisons. It also flags one rep just past the cutoff who had no planted problem, so treat the list as a reason to talk, not a verdict.

## Repository guide

| File | Purpose |
|---|---|
| [docs/requirements.md](docs/requirements.md) | Stakeholders, metric definitions, and user stories |
| [sql/01_schema.sql](sql/01_schema.sql) | Tables, keys, and constraints |
| [sql/02_load_and_clean.sql](sql/02_load_and_clean.sql) | Loads the CRM export and fixes stage history |
| [sql/03_views.sql](sql/03_views.sql) | Point-in-time deals and the forecast function |
| [sql/04_analysis.sql](sql/04_analysis.sql) | Ten business questions |
| [tests/checks.sql](tests/checks.sql) | Eight data and logic checks |
| [results/analysis_output.txt](results/analysis_output.txt) | Full output |

**SQL used:** table functions, `LATERAL` joins, window functions (`LAG`, `RANK`, `FIRST_VALUE`), CTEs, `FILTER`, `ROLLUP`, percentiles, z-scores, materialized views, and constraints.

## Run it

Requires PostgreSQL 13 or later. From the repository root:

```bash
createdb sales_pipeline
psql -d sales_pipeline -f run_all.sql
```

It ends with `ALL CHECKS PASSED`. To regenerate the data, run `python3 data/generate_data.py`.

## Assumptions and limits

- Results are as of December 31, 2025.
- Win rates use finished deals created at least 180 days earlier. Newer deals would skew the rates, because many are still open.
- A deal is "quiet" after more than 45 days with no logged activity. Quiet deals count as zero in the forecast.
- The forecast covers deals already open. It doesn't include deals created later.
