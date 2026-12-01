-- Trivia Round — push notification subscriptions.
--
-- Run after profile.sql. Safe to run twice.
--
-- A subscription is what a browser hands back when somebody turns
-- notifications on: an endpoint URL at Apple's, Google's or Mozilla's push
-- service, plus two keys that encrypt the message for that one device. It
-- belongs to a device, not an account, which is why the endpoint is the key
-- and saving it again simply moves it to whoever is signed in now.
--
-- The table has no policies at all, so no client can read or write it
-- directly — not even its own rows. Players go through the two functions
-- below; the sender (tools/send_push.py, run by GitHub Actions with the
-- service_role key) goes through push_targets() and push_forget().

create table if not exists public.push_subscriptions (
  endpoint      text primary key,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  p256dh        text not null,
  auth          text not null,
  user_agent    text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  last_sent_on  date
);

create index if not exists push_subscriptions_user_idx on public.push_subscriptions (user_id);

alter table public.push_subscriptions enable row level security;

-- ------------------------------------------------------------ for players

create or replace function public.save_push_subscription(
  p_endpoint text, p_p256dh text, p_auth text, p_user_agent text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in to turn on notifications.' using errcode = '28000';
  end if;
  -- Only real push services. Anything else would turn the sender into a
  -- machine for making signed requests to arbitrary URLs.
  if p_endpoint is null or p_endpoint !~ '^https://[^/\s]+/' or length(p_endpoint) > 1000 then
    raise exception 'That is not a push subscription.' using errcode = '22023';
  end if;
  if coalesce(p_p256dh, '') = '' or coalesce(p_auth, '') = ''
     or length(p_p256dh) > 200 or length(p_auth) > 100 then
    raise exception 'That is not a push subscription.' using errcode = '22023';
  end if;

  insert into public.push_subscriptions (endpoint, user_id, p256dh, auth, user_agent)
  values (p_endpoint, auth.uid(), p_p256dh, p_auth, left(p_user_agent, 300))
  on conflict (endpoint) do update
     set user_id    = excluded.user_id,
         p256dh     = excluded.p256dh,
         auth       = excluded.auth,
         user_agent = excluded.user_agent,
         updated_at = now();

  -- A handful of devices is plenty; past that it is stale phones.
  delete from public.push_subscriptions
   where user_id = auth.uid()
     and endpoint in (
       select endpoint from public.push_subscriptions
        where user_id = auth.uid()
        order by updated_at desc
       offset 10);
end;
$$;

create or replace function public.delete_push_subscription(p_endpoint text)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  delete from public.push_subscriptions
   where endpoint = p_endpoint and user_id = auth.uid();
$$;

revoke all on function public.save_push_subscription(text, text, text, text) from public, anon;
revoke all on function public.delete_push_subscription(text) from public, anon;
grant execute on function public.save_push_subscription(text, text, text, text) to authenticated;
grant execute on function public.delete_push_subscription(text) to authenticated;

-- ------------------------------------------------------------- for the sender

-- Everyone who should get today's reminder: subscribed, not yet reminded
-- today, and not yet started today's daily round. "Today" is Manila's.
create or replace function public.push_targets(p_date date default null)
returns table (endpoint text, p256dh text, auth text)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with d as (select coalesce(p_date, (now() at time zone 'Asia/Manila')::date) as day)
  select s.endpoint, s.p256dh, s.auth
    from public.push_subscriptions s, d
   where s.last_sent_on is distinct from d.day
     and not exists (
       select 1 from public.attempts a
        where a.user_id = s.user_id and a.mode = 'daily' and a.play_date = d.day);
$$;

-- Marks delivered subscriptions, and drops the ones the push service says
-- are gone (HTTP 404/410: the app was removed or permission withdrawn).
create or replace function public.push_forget(
  p_sent text[] default '{}', p_gone text[] default '{}', p_date date default null
)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  update public.push_subscriptions
     set last_sent_on = coalesce(p_date, (now() at time zone 'Asia/Manila')::date)
   where endpoint = any(p_sent);
  delete from public.push_subscriptions where endpoint = any(p_gone);
$$;

revoke all on function public.push_targets(date) from public, anon, authenticated;
revoke all on function public.push_forget(text[], text[], date) from public, anon, authenticated;
grant execute on function public.push_targets(date) to service_role;
grant execute on function public.push_forget(text[], text[], date) to service_role;

select p.proname,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated,
       has_function_privilege('anon', p.oid, 'execute')          as anon,
       has_function_privilege('service_role', p.oid, 'execute')  as service_role
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('save_push_subscription', 'delete_push_subscription', 'push_targets', 'push_forget')
order by p.proname;
