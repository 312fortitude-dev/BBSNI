-- Run once in Supabase Dashboard > SQL Editor.

alter table public.challenge_settings
  add column if not exists mobility_goal_minutes integer not null default 60,
  add column if not exists mobility_title text not null default 'Weekly Mobility Goal',
  add column if not exists mobility_description text not null default
    'Choose a follow-along session and build your mobility minutes.';

create table if not exists public.mobility_videos (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  youtube_url text not null,
  duration_minutes integer not null check (duration_minutes between 1 and 120),
  active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create unique index if not exists mobility_videos_youtube_url_key
  on public.mobility_videos (youtube_url);

create table if not exists public.mobility_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  video_id uuid not null references public.mobility_videos(id),
  week_start date not null,
  week_end date not null,
  watched_seconds integer not null check (watched_seconds > 0),
  credited_seconds integer not null check (credited_seconds > 0),
  credited_minutes integer not null check (credited_minutes > 0),
  completed_at timestamptz not null default now()
);

alter table public.mobility_sessions
  add column if not exists credited_seconds integer;

update public.mobility_sessions
set credited_seconds = credited_minutes * 60
where credited_seconds is null;

alter table public.mobility_sessions
  alter column credited_seconds set not null;

create index if not exists mobility_sessions_week_idx
  on public.mobility_sessions (week_start, week_end);
create index if not exists mobility_sessions_user_idx
  on public.mobility_sessions (user_id);

alter table public.mobility_videos enable row level security;
alter table public.mobility_sessions enable row level security;

drop policy if exists "Members can view mobility videos"
  on public.mobility_videos;
create policy "Members can view mobility videos"
  on public.mobility_videos for select to authenticated using (true);

drop policy if exists "Members can view mobility sessions"
  on public.mobility_sessions;
create policy "Members can view mobility sessions"
  on public.mobility_sessions for select to authenticated using (true);

drop policy if exists "Members can add their own mobility sessions"
  on public.mobility_sessions;
create policy "Members can add their own mobility sessions"
  on public.mobility_sessions for insert to authenticated
  with check (auth.uid() = user_id);

grant select on public.mobility_videos to authenticated;
grant select, insert on public.mobility_sessions to authenticated;

-- Phase 2 challenge dates and the default one-hour weekly mobility target.
update public.challenge_settings
set start_date = date '2026-07-06',
    end_date = date '2026-07-31',
    mobility_goal_minutes = 60,
    mobility_title = 'Weekly Mobility Goal',
    mobility_description =
      'Choose a 5, 10, 15, or 20-minute follow-along session and build one hour of mobility each week.',
    updated_at = now()
where id = 1;

-- Add videos in Table Editor > mobility_videos, or copy this example and
-- replace the title, YouTube link, and duration:
-- insert into public.mobility_videos
--   (title, youtube_url, duration_minutes, sort_order)
-- values
--   ('5-minute morning mobility', 'https://www.youtube.com/watch?v=VIDEO_ID', 5, 1);
