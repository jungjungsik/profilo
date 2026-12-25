-- Keep-alive heartbeat for the free-plan Supabase project.
--
-- Supabase pauses free-plan projects with too little database activity.
-- .github/workflows/supabase-keep-alive.yml calls keep_alive_ping() every
-- 6 hours so the project sees a real write as well as a read.
--
-- Must be applied before that workflow can succeed: run this file in the
-- Supabase SQL editor, or use `supabase db push`.

-- Single row, updated in place, so the heartbeat never grows the database.
create table if not exists public.keep_alive_heartbeat (
  id           smallint primary key default 1,
  last_ping_at timestamptz not null default now(),
  ping_count   bigint not null default 0,
  constraint keep_alive_heartbeat_single_row check (id = 1)
);

-- RLS on with no policy, and default privileges revoked: the RPC below is the
-- only way anon can touch this table.
alter table public.keep_alive_heartbeat enable row level security;
revoke all on public.keep_alive_heartbeat from anon, authenticated;

-- SECURITY DEFINER so it can write past RLS. It takes no input and only ever
-- touches the one row. The empty search_path requires qualified table names.
create or replace function public.keep_alive_ping()
returns json
language sql
security definer
set search_path = ''
as $$
  insert into public.keep_alive_heartbeat as h (id, last_ping_at, ping_count)
  values (1, now(), 1)
  on conflict (id) do update
    set last_ping_at = excluded.last_ping_at,
        ping_count   = h.ping_count + 1
  returning json_build_object('last_ping_at', h.last_ping_at, 'ping_count', h.ping_count);
$$;

comment on function public.keep_alive_ping() is
  'Heartbeat write for the Supabase Keep-Alive GitHub Actions workflow. '
  'Upserts the single keep_alive_heartbeat row and returns its contents.';

revoke all on function public.keep_alive_ping() from public, anon, authenticated;
grant execute on function public.keep_alive_ping() to anon;
