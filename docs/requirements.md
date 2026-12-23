# Requirements: Sales Pipeline Health

*Fictional scenario written for a portfolio project.*

## Problem

Sales leaders see one large pipeline number, but bookings keep landing below quota. They can't tell which deals are real, where deals are lost, or which reps need help.

## Stakeholders

| Stakeholder | Needs to decide |
|---|---|
| VP of Sales | What to tell finance, and which process to fix |
| Sales managers | Who to coach, and on what |
| Sales operations | Which CRM rules to enforce |
| Marketing | Which lead sources to fund |

## Metric definitions

| Metric | Definition |
|---|---|
| Finished deal | A deal marked Closed Won or Closed Lost |
| Win rate | Won deals divided by finished deals, for deals created at least 180 days ago |
| Stage reached | The furthest stage a deal got to, even if the CRM skipped a step or the deal moved backward |
| Advance rate | Deals that moved past a stage, divided by deals that reached it |
| Follow-up time | Days from the first proposal to the next logged activity |
| Quiet deal | An open deal with no activity for more than 45 days |
| Expected value | Deal amount times the past win rate for its stage and segment. Quiet deals count as zero |

## User stories

**US-1.** As the VP of Sales, I want to see where deals are lost, so that I can fix the right part of the process.
- Given a deal that skipped a stage in the CRM, when the funnel is calculated, then it still counts as having reached that stage.
- *Delivered by:* Q2, Q3, Q3b

**US-2.** As a sales manager, I want to know which reps need help and with what, so that coaching is specific and fair.
- Given a rep with harder leads, when they are compared with the team, then the comparison uses the same segment and lead source.
- Given a small gap that could be luck, when the report runs, then the rep is not listed.
- *Delivered by:* Q5, Q6

**US-3.** As the VP of Sales, I want a realistic pipeline value, so that I can give finance a number I trust.
- Given a past date, when the forecast is tested, then it uses only information available on that date.
- *Delivered by:* Q8, Q9, Q10

**US-4.** As a marketing manager, I want results by lead source, so that I can move budget to what works.
- *Delivered by:* Q4

## Open questions for stakeholders

1. Is 45 days the right cutoff for a quiet deal in every segment? Enterprise deals move more slowly.
2. Do reps log every call and email? Missing activity would make follow-up look slower than it is.
3. Who should close quiet deals: the rep, the manager, or an automatic rule?
