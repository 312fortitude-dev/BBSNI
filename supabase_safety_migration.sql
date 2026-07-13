create table if not exists public.user_blocks (
  id uuid primary key default gen_random_uuid(),
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  check (blocker_id <> blocked_user_id),
  unique (blocker_id, blocked_user_id)
);

create table if not exists public.content_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reported_user_id uuid references auth.users(id) on delete set null,
  content_type text not null check (
    content_type in ('chat_message', 'feed_post', 'feed_comment')
  ),
  content_id uuid not null,
  reason text not null check (
    reason in ('Harassment', 'Hate or abuse', 'Sexual content', 'Spam', 'Other')
  ),
  details text check (details is null or char_length(details) <= 500),
  status text not null default 'pending' check (status in ('pending', 'reviewed', 'dismissed')),
  created_at timestamptz not null default now(),
  unique (reporter_id, content_type, content_id)
);

create table if not exists public.account_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  email text,
  status text not null default 'pending' check (status in ('pending', 'completed', 'cancelled')),
  requested_at timestamptz not null default now(),
  completed_at timestamptz,
  unique (user_id)
);

create index if not exists user_blocks_blocker_idx
  on public.user_blocks (blocker_id);
create index if not exists content_reports_status_idx
  on public.content_reports (status, created_at);
create index if not exists account_deletion_status_idx
  on public.account_deletion_requests (status, requested_at);

alter table public.user_blocks enable row level security;
alter table public.content_reports enable row level security;
alter table public.account_deletion_requests enable row level security;

drop policy if exists "Members manage their own blocks" on public.user_blocks;
create policy "Members manage their own blocks"
on public.user_blocks
for all
to authenticated
using (blocker_id = auth.uid())
with check (blocker_id = auth.uid());

drop policy if exists "Members submit reports" on public.content_reports;
create policy "Members submit reports"
on public.content_reports
for insert
to authenticated
with check (reporter_id = auth.uid());

drop policy if exists "Members view their own reports" on public.content_reports;
create policy "Members view their own reports"
on public.content_reports
for select
to authenticated
using (reporter_id = auth.uid());

drop policy if exists "Members request account deletion" on public.account_deletion_requests;
create policy "Members request account deletion"
on public.account_deletion_requests
for insert
to authenticated
with check (user_id = auth.uid());

drop policy if exists "Members view their deletion request" on public.account_deletion_requests;
create policy "Members view their deletion request"
on public.account_deletion_requests
for select
to authenticated
using (user_id = auth.uid());

drop policy if exists "Members update their deletion request" on public.account_deletion_requests;
create policy "Members update their deletion request"
on public.account_deletion_requests
for update
to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());
