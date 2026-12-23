-- 01_schema.sql
-- Creates every table. Safe to re-run: it rebuilds from zero.

DROP SCHEMA IF EXISTS sales CASCADE;
CREATE SCHEMA sales;
SET search_path TO sales;

-- The snapshot date keeps results the same no matter when this is run.
CREATE TABLE report_params (as_of DATE NOT NULL);
INSERT INTO report_params VALUES ('2025-12-31');

CREATE TABLE stages (
    stage_name  TEXT PRIMARY KEY,
    stage_order INT NOT NULL UNIQUE
);
INSERT INTO stages VALUES
    ('Prospecting', 1), ('Qualified', 2), ('Demo', 3), ('Proposal', 4),
    ('Negotiation', 5), ('Closed Won', 6), ('Closed Lost', 7);

CREATE TABLE reps (
    rep_id   INT PRIMARY KEY,
    rep_name TEXT NOT NULL,
    region   TEXT NOT NULL
);

CREATE TABLE accounts (
    account_id INT PRIMARY KEY,
    segment    TEXT NOT NULL CHECK (segment IN ('SMB', 'Mid-Market', 'Enterprise'))
);

CREATE TABLE opportunities (
    opp_id              INT PRIMARY KEY,
    account_id          INT NOT NULL REFERENCES accounts,
    rep_id              INT NOT NULL REFERENCES reps,
    source              TEXT NOT NULL,
    created_date        DATE NOT NULL,
    amount              NUMERIC(12,2) NOT NULL CHECK (amount > 0),
    expected_close_date DATE NOT NULL
);

CREATE TABLE stg_stage_history (opp_id INT, stage TEXT, entered_date DATE);

CREATE TABLE stage_history (
    opp_id       INT  NOT NULL REFERENCES opportunities,
    stage_name   TEXT NOT NULL REFERENCES stages,
    entered_date DATE NOT NULL,
    PRIMARY KEY (opp_id, stage_name, entered_date)
);

CREATE TABLE activities (
    opp_id        INT  NOT NULL REFERENCES opportunities,
    activity_date DATE NOT NULL,
    activity_type TEXT NOT NULL
);
CREATE INDEX ix_activities_opp_date ON activities (opp_id, activity_date);

CREATE TABLE quotas (
    rep_id        INT  NOT NULL REFERENCES reps,
    quarter_start DATE NOT NULL,
    quota         NUMERIC(12,2) NOT NULL,
    PRIMARY KEY (rep_id, quarter_start)
);
