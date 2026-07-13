-- Run this once in Supabase Dashboard > SQL Editor.
-- After that, update the single row to change challenge dates without
-- publishing a new version of the app.

create table if not exists public.challenge_settings (
  id smallint primary key default 1 check (id = 1),
  start_date date not null,
  end_date date not null,
  default_step_goal integer not null default 10000,
  water_goal_cups integer not null default 13,
  water_cup_ml integer not null default 200,
  reminder_hour integer not null default 20,
  reminder_title text not null default 'Your daily goals are waiting',
  reminder_body text not null default 'A few ticks left? Finish your BBSNI list before the day ends.',
  penalty_amount numeric not null default 2,
  penalty_unit text not null default '$',
  penalty_unit_position text not null default 'prefix',
  penalty_board_title text not null default 'Current punishment fund',
  penalty_description text not null default 'Mid-year kava & drinks woop woop.',
  penalty_member_suffix text not null default 'owed to the squad',
  mobility_goal_minutes integer not null default 60,
  mobility_title text not null default 'Weekly Mobility Goal',
  mobility_description text not null default 'Choose a follow-along session and build your mobility minutes.',
  daily_tasks jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  constraint challenge_settings_valid_dates check (end_date >= start_date),
  constraint challenge_settings_step_goal_positive check (default_step_goal > 0),
  constraint challenge_settings_water_cups_positive check (water_goal_cups > 0),
  constraint challenge_settings_cup_ml_positive check (water_cup_ml > 0),
  constraint challenge_settings_reminder_hour_valid check (reminder_hour between 0 and 23),
  constraint challenge_settings_penalty_amount_positive check (penalty_amount > 0),
  constraint challenge_settings_penalty_position_valid check (penalty_unit_position in ('prefix', 'suffix'))
);

alter table public.challenge_settings
  add column if not exists default_step_goal integer not null default 10000,
  add column if not exists water_goal_cups integer not null default 13,
  add column if not exists water_cup_ml integer not null default 200,
  add column if not exists reminder_hour integer not null default 20,
  add column if not exists reminder_title text not null default 'Your daily goals are waiting',
  add column if not exists reminder_body text not null default 'A few ticks left? Finish your BBSNI list before the day ends.',
  add column if not exists penalty_amount numeric not null default 2,
  add column if not exists penalty_unit text not null default '$',
  add column if not exists penalty_unit_position text not null default 'prefix',
  add column if not exists penalty_board_title text not null default 'Current punishment fund',
  add column if not exists penalty_description text not null default 'Mid-year kava & drinks woop woop.',
  add column if not exists penalty_member_suffix text not null default 'owed to the squad',
  add column if not exists mobility_goal_minutes integer not null default 60,
  add column if not exists mobility_title text not null default 'Weekly Mobility Goal',
  add column if not exists mobility_description text not null default 'Choose a follow-along session and build your mobility minutes.',
  add column if not exists daily_tasks jsonb not null default '[]'::jsonb;

alter table public.challenge_settings enable row level security;

drop policy if exists "Authenticated members can read challenge settings"
  on public.challenge_settings;

create policy "Authenticated members can read challenge settings"
  on public.challenge_settings
  for select
  to authenticated
  using (true);

grant select on public.challenge_settings to authenticated;

insert into public.challenge_settings (
  id,
  start_date,
  end_date,
  default_step_goal,
  water_goal_cups,
  water_cup_ml,
  reminder_hour,
  reminder_title,
  reminder_body,
  penalty_amount,
  penalty_unit,
  penalty_unit_position,
  penalty_board_title,
  penalty_description,
  penalty_member_suffix,
  mobility_goal_minutes,
  mobility_title,
  mobility_description,
  daily_tasks
)
values (
  1,
  date '2026-07-01',
  date '2026-07-31',
  10000,
  13,
  200,
  20,
  'Your daily goals are waiting',
  'A few ticks left? Finish your BBSNI list before the day ends.',
  2,
  '$',
  'prefix',
  'Current punishment fund',
  'Mid-year kava & drinks woop woop.',
  'owed to the squad',
  60,
  'Weekly Mobility Goal',
  'Choose a follow-along session and build your mobility minutes.',
  '[
    {"id":"steps","name":"Daily steps","note":"Sync device steps or upload a watch/phone screenshot as proof.","needs_photo":true,"enabled":true},
    {"id":"water","name":"2.5L water intake","note":"No liquid calories - water, black coffee, plain tea only.","needs_photo":false,"enabled":true},
    {"id":"protein","name":"80-100g protein","note":"Eggs, chicken, tuna, greek yoghurt, cottage cheese, whey.","needs_photo":false,"enabled":true},
    {"id":"vegetables","name":"1 serving vegetables","note":"Upload a plate photo, lunchbox snap, or smoothie/greens proof.","needs_photo":true,"enabled":true},
    {"id":"fibre","name":"20g+ fibre","note":"Oats, chia, lentils, beans, kumara, berries, pears, apples, Weet-Bix, and high-fibre wraps all count.","needs_photo":false,"enabled":true},
    {"id":"exercise","name":"30 mins exercise","note":"Class, walk, swim - anything counts!","needs_photo":false,"enabled":true},
    {"id":"noliqcal","name":"No liquid calories / alcohol","note":"No sugary drinks, or alcohol.","needs_photo":false,"enabled":true}
  ]'::jsonb
)
on conflict (id) do update
set start_date = excluded.start_date,
    end_date = excluded.end_date,
    default_step_goal = excluded.default_step_goal,
    water_goal_cups = excluded.water_goal_cups,
    water_cup_ml = excluded.water_cup_ml,
    reminder_hour = excluded.reminder_hour,
    reminder_title = excluded.reminder_title,
    reminder_body = excluded.reminder_body,
    penalty_amount = excluded.penalty_amount,
    penalty_unit = excluded.penalty_unit,
    penalty_unit_position = excluded.penalty_unit_position,
    penalty_board_title = excluded.penalty_board_title,
    penalty_description = excluded.penalty_description,
    penalty_member_suffix = excluded.penalty_member_suffix,
    mobility_goal_minutes = excluded.mobility_goal_minutes,
    mobility_title = excluded.mobility_title,
    mobility_description = excluded.mobility_description,
    daily_tasks = excluded.daily_tasks,
    updated_at = now();

-- Future date change example:
-- update public.challenge_settings
-- set start_date = date '2026-08-01',
--     end_date = date '2026-08-31',
--     updated_at = now()
-- where id = 1;

-- Other settings can be changed in Supabase > Table Editor >
-- challenge_settings. reminder_hour uses 24-hour time (20 means 8pm).
-- Keep the existing daily task IDs because they map to daily_logs columns.
-- Tasks can be renamed, reordered, disabled, or have needs_photo changed.
