-- Run once in Supabase Dashboard > SQL Editor before releasing app build 10.

alter table public.mobility_sessions
  add column if not exists credited_seconds integer;

update public.mobility_sessions
set credited_seconds = credited_minutes * 60
where credited_seconds is null;

alter table public.mobility_sessions
  alter column credited_seconds set not null;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'mobility_sessions_credited_seconds_positive'
      and conrelid = 'public.mobility_sessions'::regclass
  ) then
    alter table public.mobility_sessions
      add constraint mobility_sessions_credited_seconds_positive
      check (credited_seconds > 0);
  end if;
end $$;
