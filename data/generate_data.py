"""Generate synthetic CRM data (standard library only).

The data is fictional. Patterns are planted on purpose so the SQL has
something to find: slow proposal follow-up loses deals, lead sources differ in
quality, four reps underperform, and some deals go quiet but stay open.
The CRM export also has duplicate rows, inconsistent stage names, skipped
stages, and deals that move backward.

Usage: python3 data/generate_data.py
"""
import csv
import math
import random
from datetime import date, timedelta
from pathlib import Path

random.seed(11)
OUT = Path(__file__).resolve().parent
START, AS_OF = date(2024, 1, 1), date(2025, 12, 31)
N_REPS, N_ACCOUNTS, N_DEALS = 40, 3_000, 9_000
STAGES = ["Prospecting", "Qualified", "Demo", "Proposal", "Negotiation"]
ADVANCE = {"Prospecting": 0.66, "Qualified": 0.74, "Demo": 0.72, "Negotiation": 0.80}
MEDIAN_DAYS = {"Prospecting": 10, "Qualified": 12, "Demo": 14, "Proposal": 18, "Negotiation": 14}
SEGMENTS = {"SMB": (0.55, 6_000, 0.8), "Mid-Market": (0.32, 22_000, 1.0), "Enterprise": (0.13, 80_000, 1.5)}
SOURCES = {"Inbound": (0.34, 1.05), "Outbound": (0.36, 0.92), "Event": (0.18, 0.72), "Referral": (0.12, 1.28)}
SLOW_FOLLOW_UP, WEAK_DEMO = {7, 23}, {15, 34}  # reps with a planted problem

FIRST = ["Avery", "Jordan", "Casey", "Riley", "Morgan", "Taylor", "Quinn", "Reese", "Skyler", "Dakota"]
LAST = ["Bennett", "Coleman", "Diaz", "Ellis", "Foster", "Grant", "Hughes", "Iverson"]


def pick(d):
    return random.choices(list(d), [v[0] for v in d.values()])[0]


def days(median, sigma=0.6):
    return max(1, round(random.lognormvariate(math.log(median), sigma)))


def write(name, header, rows):
    with open(OUT / name, "w", newline="") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(header)
        w.writerows(rows)
    print(f"{name}: {len(rows):,} rows")


people = random.sample([f"{a} {b}" for a in FIRST for b in LAST], N_REPS)
reps = [(i, n, ["East", "Central", "West", "South"][i % 4]) for i, n in enumerate(people, 1)]
accounts = [(i, pick(SEGMENTS)) for i in range(1, N_ACCOUNTS + 1)]

deals, history, activities, won = [], [], [], []
for deal in range(1, N_DEALS + 1):
    account, segment = random.choice(accounts)
    _, size, pace = SEGMENTS[segment]
    source = pick(SOURCES)
    rep = random.randint(1, N_REPS)
    created = START + timedelta(days=random.randrange((AS_OF - START).days))
    amount = round(random.lognormvariate(math.log(size), 0.5), -2)
    deals.append((deal, account, rep, source, created, int(amount), created + timedelta(days=int(85 * pace * random.uniform(0.7, 1.3)))))

    goes_quiet = random.random() < 0.05
    quiet_stage = random.choice(STAGES[1:4]) if goes_quiet else None
    now, events, acts = created, [], []
    for stage in STAGES:
        events.append((stage, now))
        length = days(MEDIAN_DAYS[stage] * pace)
        first_touch = random.randint(1, 6)
        if stage == "Proposal":
            length = max(9, length)
            first_touch = days(8 if rep in SLOW_FOLLOW_UP else 4, 0.7)
            chance = 0.72 if first_touch <= 3 else 0.55 if first_touch <= 7 else 0.36
        else:
            chance = ADVANCE[stage]
            if stage == "Prospecting":
                chance = min(0.95, chance * SOURCES[source][1])
            if stage == "Demo" and rep in WEAK_DEMO:
                chance = 0.46
        touch = first_touch
        while touch < length:
            acts.append(now + timedelta(days=touch))
            touch += random.randint(3, 12)
        if stage == quiet_stage:
            break
        end = now + timedelta(days=length)
        if stage == "Proposal" and random.random() < 0.06:  # moves back, then returns
            events += [("Demo", now + timedelta(days=length // 2)), ("Proposal", end)]
            end += timedelta(days=days(8))
        now = end
        if random.random() >= chance:
            events.append(("Closed Lost", now))
            break
    else:
        events.append(("Closed Won", now))
    if random.random() < 0.08:  # rep skipped logging the Demo stage
        events = [e for e in events if e[0] != "Demo"]
    history += [(deal, s, d) for s, d in events if d <= AS_OF]
    activities += [(deal, d, random.choice(["Call", "Email", "Email", "Meeting"])) for d in acts if d <= AS_OF]
    if events[-1][0] == "Closed Won" and events[-1][1] <= AS_OF:
        won.append((events[-1][1], amount))

# Quotas are set a little above what the team really closes
booked_2025 = sum(a for d, a in won if d.year == 2025)
quota = int(round(booked_2025 / N_REPS / 4 * 1.12, -3))
quotas = [(r[0], q, quota) for r in reps for q in ("2025-01-01", "2025-04-01", "2025-07-01", "2025-10-01", "2026-01-01")]

dirty = []
for deal, stage, day in history:
    r = random.random()
    label = stage.upper() if r < 0.02 else f" {stage}" if r < 0.03 else stage.replace("Closed ", "Closed-") if r < 0.06 else stage
    dirty.append((deal, label, day))
    if random.random() < 0.01:
        dirty.append((deal, label, day))

write("reps.csv", ["rep_id", "rep_name", "region"], reps)
write("accounts.csv", ["account_id", "segment"], accounts)
write("opportunities.csv", ["opp_id", "account_id", "rep_id", "source", "created_date", "amount", "expected_close_date"], deals)
write("stage_history.csv", ["opp_id", "stage", "entered_date"], dirty)
write("activities.csv", ["opp_id", "activity_date", "activity_type"], activities)
write("quotas.csv", ["rep_id", "quarter_start", "quota"], quotas)
