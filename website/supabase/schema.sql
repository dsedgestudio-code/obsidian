-- Obsidian accounts: run once in Supabase -> SQL Editor -> New query -> Run.
--
-- What is stored, and nothing else:
--   my_list        the titles a person saved            ("movie/27205")
--   watch_history  what they played, with season/episode, newest kept
--   my_media       NAMES of files they played from their own device
--                  (the files themselves are never uploaded)
-- Google sign-in itself is handled by Supabase Auth (auth.users holds the
-- Google id, email and name).
--
-- Every table has row level security: a signed-in person can read and change
-- only their own rows. The site's public ("anon") key is visible to anyone in
-- the browser, so these policies are the protection, not the key.
-- `(select auth.uid())` instead of bare auth.uid() lets Postgres evaluate it
-- once per query rather than per row.

create table if not exists public.my_list (
  user_id   uuid not null references auth.users (id) on delete cascade,
  item_key  text not null check (item_key ~ '^(movie|tv)/[0-9]+$'),
  added_at  timestamptz not null default now(),
  primary key (user_id, item_key)
);

create table if not exists public.watch_history (
  user_id    uuid not null references auth.users (id) on delete cascade,
  item_key   text not null check (item_key ~ '^(movie|tv)/[0-9]+$'),
  season     int,
  episode    int,
  watched_at timestamptz not null default now(),
  primary key (user_id, item_key)
);

create table if not exists public.my_media (
  user_id   uuid not null references auth.users (id) on delete cascade,
  name      text not null check (char_length(name) between 1 and 300),
  played_at timestamptz not null default now(),
  primary key (user_id, name)
);

alter table public.my_list       enable row level security;
alter table public.watch_history enable row level security;
alter table public.my_media      enable row level security;

do $$
declare t text;
begin
  foreach t in array array['my_list', 'watch_history', 'my_media'] loop
    execute format('drop policy if exists "own rows: read"   on public.%I', t);
    execute format('drop policy if exists "own rows: add"    on public.%I', t);
    execute format('drop policy if exists "own rows: change" on public.%I', t);
    execute format('drop policy if exists "own rows: remove" on public.%I', t);
    execute format('create policy "own rows: read" on public.%I for select to authenticated using ((select auth.uid()) = user_id)', t);
    execute format('create policy "own rows: add" on public.%I for insert to authenticated with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "own rows: change" on public.%I for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "own rows: remove" on public.%I for delete to authenticated using ((select auth.uid()) = user_id)', t);
  end loop;
end $$;

-- "Delete my account and data": removes the person from Supabase Auth, and
-- `on delete cascade` above removes every row they had. Runs with the
-- definer's rights only for this one statement, and only ever on the caller.
create or replace function public.delete_my_account()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from auth.users where id = (select auth.uid());
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
