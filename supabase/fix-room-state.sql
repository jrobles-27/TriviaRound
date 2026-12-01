-- Trivia Round — room_state() writes, so it cannot be STABLE.
--
-- Joining a room failed with:
--
--     ERROR: UPDATE is not allowed in a non-volatile function
--
-- room_state() is declared `stable` in match.sql, and alongside the reads it
-- also stamps the caller's presence:
--
--     update public.room_players set last_seen = now()
--      where room_id = rm.id and user_id = me;
--
-- A STABLE function may not modify anything, so the first call that reached
-- that line raised. It has been wrong since match.sql was written and only
-- surfaced when somebody actually joined a room — the heartbeat is what
-- sweep_rooms() reads to decide a room is abandoned, so it earns its place;
-- the marker is what is wrong.
--
-- ALTER rather than CREATE OR REPLACE, deliberately: the body is correct and
-- retyping it here would mean two copies to keep in step.

alter function public.room_state(int) volatile;

select p.proname,
       case p.provolatile when 'v' then 'volatile'
                          when 's' then 'stable'
                          when 'i' then 'immutable' end as volatility
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('room_state', 'list_rooms', 'sweep_rooms', 'reset_room')
order by p.proname;
