-- Run once in the Supabase SQL editor.
create table if not exists public.backups (
  user_id uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  data jsonb not null,
  updated_at timestamptz not null default now()
);

alter table public.backups enable row level security;
revoke all on public.backups from anon;
grant select, insert, update, delete on public.backups to authenticated;

create policy "own backup" on public.backups
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
