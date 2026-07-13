alter table public.profiles
  add column if not exists daily_step_goal integer not null default 10000;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'profiles_daily_step_goal_reasonable'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_daily_step_goal_reasonable
      check (daily_step_goal between 1000 and 50000);
  end if;
end $$;

alter table public.daily_logs
  add column if not exists steps_count integer not null default 0,
  add column if not exists steps_source text,
  add column if not exists steps_synced_at timestamptz;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'daily_logs_steps_count_non_negative'
      and conrelid = 'public.daily_logs'::regclass
  ) then
    alter table public.daily_logs
      add constraint daily_logs_steps_count_non_negative
      check (steps_count >= 0);
  end if;
end $$;

-- Example per-member customization:
-- update public.profiles
-- set daily_step_goal = 8000
-- where email = 'member@example.com';
