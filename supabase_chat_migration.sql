create table if not exists public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  full_name text not null,
  message text not null check (char_length(trim(message)) between 1 and 1000),
  created_at timestamptz not null default now()
);

create table if not exists public.chat_reactions (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.chat_messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  full_name text not null,
  emoji text not null check (emoji in ('👍', '🍆')),
  created_at timestamptz not null default now(),
  unique (message_id, user_id, emoji)
);

create index if not exists chat_messages_created_at_idx
  on public.chat_messages (created_at desc);

create index if not exists chat_reactions_message_id_idx
  on public.chat_reactions (message_id);

alter table public.chat_messages enable row level security;
alter table public.chat_reactions enable row level security;

drop policy if exists "Approved members can read chat messages" on public.chat_messages;
create policy "Approved members can read chat messages"
on public.chat_messages
for select
to authenticated
using (
  exists (
    select 1
    from public.profiles
    where profiles.id = auth.uid()
      and profiles.approved = true
  )
);

drop policy if exists "Approved members can send chat messages" on public.chat_messages;
create policy "Approved members can send chat messages"
on public.chat_messages
for insert
to authenticated
with check (
  user_id = auth.uid()
  and exists (
    select 1
    from public.profiles
    where profiles.id = auth.uid()
      and profiles.approved = true
  )
);

drop policy if exists "Members can delete their own chat messages" on public.chat_messages;
create policy "Members can delete their own chat messages"
on public.chat_messages
for delete
to authenticated
using (user_id = auth.uid());

drop policy if exists "Approved members can read chat reactions" on public.chat_reactions;
create policy "Approved members can read chat reactions"
on public.chat_reactions
for select
to authenticated
using (
  exists (
    select 1
    from public.profiles
    where profiles.id = auth.uid()
      and profiles.approved = true
  )
);

drop policy if exists "Approved members can add chat reactions" on public.chat_reactions;
create policy "Approved members can add chat reactions"
on public.chat_reactions
for insert
to authenticated
with check (
  user_id = auth.uid()
  and exists (
    select 1
    from public.profiles
    where profiles.id = auth.uid()
      and profiles.approved = true
  )
);

drop policy if exists "Members can delete their own chat reactions" on public.chat_reactions;
create policy "Members can delete their own chat reactions"
on public.chat_reactions
for delete
to authenticated
using (user_id = auth.uid());
