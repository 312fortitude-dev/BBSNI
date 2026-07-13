# Supabase challenge configuration

Run `supabase_challenge_settings.sql` once in the Supabase SQL Editor. After
the updated app is published, open **Table Editor > challenge_settings** and
edit row `1` to manage:

- challenge start and end dates
- default step goal fallback
- water cup target and cup size
- daily reminder hour, title, and message
- penalty amount, unit, display position, and wording
- weekly mobility target, title, description, and video catalogue
- daily task order, wording, proof-photo requirement, and enabled state

`reminder_hour` uses 24-hour time, so `20` is 8pm.

## Penalty examples

Money: `penalty_amount = 2`, `penalty_unit = $`, and
`penalty_unit_position = prefix`.

Burpees: `penalty_amount = 5`, `penalty_unit = burpees`, and
`penalty_unit_position = suffix`.

Running: `penalty_amount = 0.5`, `penalty_unit = km`, and
`penalty_unit_position = suffix`.

The amount is multiplied by the number of missed daily tasks. The database
continues storing the missed-task count, so changing the display rule does not
discard anyone's history.

Run `supabase_penalty_settlements.sql` once to let members settle penalties as
they go. Members enter the quantity paid or completed and must attach a proof
photo. The penalty board then shows settled and remaining totals. Proof is also
posted to the activity feed.

Run `supabase_mobility_migration.sql` once for the Weekly Mobility Goal. Add or
disable videos in **Table Editor > mobility_videos**. Each row needs a title,
YouTube link, accurate duration in minutes, and sort order. Completed sessions
are stored in `mobility_sessions` and reset on the leaderboard each Monday.

Run `supabase_mobility_time_migration.sql` before build 10. It allows members
to save partial sequential watch time using seconds, while completed videos
still receive their full configured duration.

The supported daily task IDs are `steps`, `water`, `protein`, `vegetables`,
`fibre`, `exercise`, and `noliqcal`. Keep these IDs unchanged because they map
to existing progress fields. Set `enabled` to `false` to hide a task.

Change task rules before a challenge begins where possible. Enabling or
disabling a task during a challenge changes the task total used when penalties
are recalculated.
