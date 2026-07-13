-- Run once in Supabase Dashboard > SQL Editor.

create table if not exists public.penalty_settlements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  challenge_start date not null,
  challenge_end date not null,
  quantity numeric not null check (quantity > 0),
  proof_path text not null,
  note text,
  created_at timestamptz not null default now()
);

create index if not exists penalty_settlements_challenge_idx
  on public.penalty_settlements (challenge_start, challenge_end);

create index if not exists penalty_settlements_user_idx
  on public.penalty_settlements (user_id);

alter table public.penalty_settlements enable row level security;

drop policy if exists "Members can view penalty settlements"
  on public.penalty_settlements;
create policy "Members can view penalty settlements"
  on public.penalty_settlements
  for select
  to authenticated
  using (true);

drop policy if exists "Members can submit their own penalty settlements"
  on public.penalty_settlements;
create policy "Members can submit their own penalty settlements"
  on public.penalty_settlements
  for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "Members can delete their own penalty settlements"
  on public.penalty_settlements;
create policy "Members can delete their own penalty settlements"
  on public.penalty_settlements
  for delete
  to authenticated
  using (auth.uid() = user_id);

grant select, insert, delete on public.penalty_settlements to authenticated;
