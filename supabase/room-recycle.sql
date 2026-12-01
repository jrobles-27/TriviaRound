-- Trivia Round — give a finished room back sooner.
--
-- Run after match-rules.sql. Safe to run twice.
--
-- The old rule reset a finished room when every player had been gone for 90
-- seconds, or ten minutes after it finished. In practice players sit on the
-- results screen, so last_seen keeps ticking and the ten minutes is what
-- actually applies: a room stayed out of circulation for ten minutes after a
-- two-minute game. With twelve rooms that is most of them, most of the time.
--
-- Two minutes is long enough to read the results and short enough that the
-- lobby does not fill with corpses.

create or replace function public.sweep_rooms()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare r record;
begin
  for r in
    select rm.id
    from public.rooms rm
    left join public.room_players rp
      on rp.room_id = rm.id and rp.last_seen > now() - interval '90 seconds'
    where rm.status <> 'open'
    group by rm.id, rm.finished_at, rm.status
    having count(rp.user_id) = 0
        or (max(rm.finished_at) is not null
            and max(rm.finished_at) < now() - interval '2 minutes')
  loop
    perform public.reset_room(r.id);
  end loop;
end;
$$;

grant execute on function public.sweep_rooms() to authenticated;
revoke all on function public.reset_room(int) from public, anon, authenticated;

select count(*) filter (where status = 'open')     as open_rooms,
       count(*) filter (where status = 'playing')  as playing,
       count(*) filter (where status = 'finished') as finished
from public.rooms;
