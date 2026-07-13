-- Run after supabase_mobility_migration.sql.
-- This is safe to rerun: matching YouTube links are updated, not duplicated.

insert into public.mobility_videos (
  title,
  youtube_url,
  duration_minutes,
  active,
  sort_order
)
values
  (
    '5mins Daily Mobility',
    'https://www.youtube.com/watch?v=sAf67xFS-qE',
    5,
    true,
    1
  ),
  (
    '5mins Daily Mobility',
    'https://www.youtube.com/watch?v=G2ciDpFx1GM',
    5,
    true,
    2
  ),
  (
    '10mins Daily Mobility',
    'https://www.youtube.com/watch?v=4pfCBO3BGvg',
    10,
    true,
    3
  ),
  (
    '15mins Daily Mobility',
    'https://www.youtube.com/watch?v=g_tea8ZNk5A',
    15,
    true,
    4
  ),
  (
    '20 Minute Mobility Flow Routine - Full Body',
    'https://www.youtube.com/watch?v=tg6zZF6pRg0',
    20,
    true,
    5
  ),
  (
    '25mins Deep Stretch',
    'https://www.youtube.com/watch?v=tnZ96Y2C28Y',
    25,
    true,
    6
  ),
  (
    '30mins Full Body Stretch',
    'https://www.youtube.com/watch?v=CY6QP4ofwx4',
    30,
    true,
    7
  )
on conflict (youtube_url) do update
set title = excluded.title,
    duration_minutes = excluded.duration_minutes,
    active = excluded.active,
    sort_order = excluded.sort_order;
