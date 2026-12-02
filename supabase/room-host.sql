-- Trivia Round — the room hands itself on when the host disappears.
--
-- Run after match-reveal.sql. Safe to run twice.
--
-- The rule asked for
-- ------------------
-- The host leaves, the room goes to whoever got there next. That one leaves,
-- it goes to the next. The last one leaves and the room closes.
--
-- leave_room() already did exactly this — for somebody who presses Leave
-- Room. Almost nobody does. They close the tab, the laptop sleeps, the train
-- goes into a tunnel, and none of those call anything. So the room kept a
-- host who was not there, nobody else could configure or start it, and the
-- slot stayed occupied until a human noticed. sweep_rooms() did not help:
-- `where rm.status <> 'open'` meant a *waiting* room was never looked at,
-- which is the only state where having a host matters.
--
-- Presence, not goodbyes
-- ----------------------
-- Every player in a room calls room_state() every 2.5 seconds and that
-- stamps room_players.last_seen. So "left" is a question the database can
-- answer by itself, however the player went, and reap_room() below asks it.
--
-- Ninety seconds, and not less. A background tab has its timers throttled to
-- about one a minute, so somebody who switches away while waiting for friends
-- is still reporting in — just slowly. A 30-second window would throw them
-- out of the room for looking at something else.
--
-- A waiting room drops stale players; a running one does not. Mid-match that
-- row carries the score, and a reload must not cost anyone their points.
-- A running room with nobody left in it is reset whole instead.
--
-- Pressing Leave Room is still instant. This is the floor, not the path.

-- ------------------------------------------------------------- reap_room

/**
 * Bring one room's membership up to date: drop players who have stopped
 * reporting in, hand the room to the longest-serving player left, and reset
 * it when there is nobody. Internal — room_state() and sweep_rooms() call it.
 */
create or replace function public.reap_room(p_room_id int)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  n int;
  heir uuid;
  gone constant interval := interval '90 seconds';
begin
  -- Fast path, and it matters: room_state() calls this on every poll, so ten
  -- players is four calls a second on one room. A FOR UPDATE here is held
  -- until the surrounding transaction commits, which would put every
  -- player's room_state behind every other player's for no reason. Almost
  -- every call has nothing to do, and this says so without taking the lock.
  select * into rm from public.rooms where id = p_room_id;
  if not found then
    return;
  end if;

  if rm.host_id is not null
     and exists (select 1 from public.room_players
                  where room_id = rm.id and user_id = rm.host_id
                    and last_seen > now() - gone)
     and not exists (select 1 from public.room_players
                      where room_id = rm.id and last_seen < now() - gone)
  then
    return;  -- the host is here and reporting in, and nobody has gone quiet
  end if;

  -- Locking `rooms` first is the ordering every other function here follows,
  -- deliberately: leave_room() used to delete from room_players before
  -- touching rooms, which is the opposite order and a deadlock waiting for
  -- two people to leave at once. It locks the room first now too.
  select * into rm from public.rooms where id = p_room_id for update;
  if not found then
    return;
  end if;

  if rm.status = 'open' then
    delete from public.room_players
     where room_id = rm.id and last_seen < now() - gone;
  else
    -- A round nobody is watching any more goes back in the pool whole,
    -- scores and all. Players are not dropped one by one here.
    if not exists (select 1 from public.room_players
                    where room_id = rm.id and last_seen > now() - gone) then
      perform public.reset_room(rm.id);
      return;
    end if;
  end if;

  select count(*) into n from public.room_players where room_id = rm.id;

  if n = 0 then
    -- Only write if there is something to clear. These twelve rows are in the
    -- realtime publication, so an unconditional reset would push an update to
    -- every lobby on screen once a minute, for ever.
    if rm.status <> 'open'
       or rm.host_id is not null
       or coalesce(array_length(rm.question_ids, 1), 0) > 0
       or coalesce(cardinality(rm.categories), 0) > 0
       or exists (select 1 from public.room_pass where room_id = rm.id) then
      perform public.reset_room(rm.id);
    end if;
    return;
  end if;

  -- Hand it on if the host has left, or has stopped reporting in for long
  -- enough to count as left.
  if rm.host_id is null
     or not exists (select 1 from public.room_players
                     where room_id = rm.id and user_id = rm.host_id
                       and last_seen > now() - gone) then

    -- "Whoever got there next": oldest join wins, among the people actually
    -- still here. user_id breaks a tie so two players who joined in the same
    -- millisecond do not swap the room back and forth between calls.
    --
    -- The freshness test is not redundant. An open room has already dropped
    -- its stale players, but a running one has not — it keeps everybody for
    -- their scores — so without this the room would be handed straight back
    -- to the host who just went quiet, because they joined first.
    select user_id into heir
      from public.room_players
     where room_id = rm.id
       and last_seen > now() - gone
     order by joined_at, user_id
     limit 1;

    if heir is not null and heir is distinct from rm.host_id then
      update public.rooms set host_id = heir, updated_at = now() where id = rm.id;
    end if;
  end if;
end;
$$;

revoke all on function public.reap_room(int) from public, anon, authenticated;

-- ------------------------------------------------------------ leave_room

-- Unchanged in what it does; it takes the room lock first now, so it cannot
-- deadlock against reap_room(), and it leans on reap_room() for the handover
-- rather than keeping a second copy of the same rule.
create or replace function public.leave_room(p_room_id int)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  perform 1 from public.rooms where id = p_room_id for update;
  if not found then
    return;
  end if;

  delete from public.room_players
   where room_id = p_room_id and user_id = auth.uid();

  perform public.reap_room(p_room_id);
end;
$$;

-- Supabase's default privileges grant EXECUTE to anon by name as well as to
-- authenticated, and leaving a room is not something a caller with no
-- identity can meaningfully do.
revoke all on function public.leave_room(int) from public, anon;
grant execute on function public.leave_room(int) to authenticated;

-- ----------------------------------------------------------- sweep_rooms

create or replace function public.sweep_rooms()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare r record;
begin
  -- A finished room goes back in the pool two minutes after the last
  -- question, whether or not people are still sitting on the scores.
  for r in
    select id from public.rooms
     where status = 'finished'
       and finished_at is not null
       and finished_at < now() - interval '2 minutes'
  loop
    perform public.reset_room(r.id);
  end loop;

  for r in select id from public.rooms order by id loop
    perform public.reap_room(r.id);
  end loop;
end;
$$;

grant execute on function public.sweep_rooms() to authenticated;

-- ------------------------------------------------------------ room_state

-- The only change is the first line of the body. Without it the handover
-- waits for somebody to open the lobby or for the once-a-minute cron job,
-- and the people it matters to — the ones sitting in the room watching a
-- host who is not there — are the ones not doing either.
create or replace function public.room_state(p_room_id int)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  me uuid := auth.uid();
  qid bigint;                -- the live question, if there is one
  answered boolean := false;
  pending boolean := false;  -- the ten seconds before question one
  revealing boolean := false;
  deadline timestamptz;
  reveal_at timestamptz;
  shown_qid bigint;          -- the question whose result is on show
  counted bigint[];          -- questions whose points may be displayed
  total_q int;
begin
  perform public.reap_room(p_room_id);

  select * into rm from public.rooms where id = p_room_id;
  if not found then
    raise exception 'No such room.' using errcode = '22023';
  end if;

  total_q := coalesce(array_length(rm.question_ids, 1), 0);

  pending := rm.status = 'playing'
             and rm.starts_at is not null
             and now() < rm.starts_at;

  if rm.status = 'playing' and not pending and total_q > rm.current_index then
    qid := rm.question_ids[rm.current_index + 1];
    select exists (
      select 1 from public.room_answers
       where room_id = rm.id and user_id = me and question_id = qid
    ) into answered;

    if rm.round_started_at is not null then
      deadline  := rm.round_started_at + make_interval(secs => rm.seconds_per_question);
      reveal_at := deadline + interval '1 second';
      revealing := now() > reveal_at;
    end if;
  end if;

  -- A question's points become public when its reveal opens, and not before.
  -- Everything already past counts; the live one counts only once revealed.
  if rm.status = 'finished' then
    counted   := rm.question_ids[1:total_q];
    shown_qid := rm.question_ids[total_q];
  elsif revealing then
    counted   := rm.question_ids[1:rm.current_index + 1];
    shown_qid := qid;
  else
    counted   := rm.question_ids[1:rm.current_index];
    shown_qid := null;
  end if;

  update public.room_players set last_seen = now()
   where room_id = rm.id and user_id = me;

  return jsonb_build_object(
    'room_id', rm.id,
    'code', rm.code,
    'status', rm.status,
    'is_host', rm.host_id = me,
    'in_room', exists (select 1 from public.room_players
                        where room_id = rm.id and user_id = me),
    'locked', exists (select 1 from public.room_pass rpw where rpw.room_id = rm.id),
    'question_count', rm.question_count,
    'seconds_per_question', rm.seconds_per_question,
    'total', case when total_q > 0 then total_q else rm.question_count end,
    'index', rm.current_index,
    -- The page compares these against server_now, not against the clock on
    -- the machine it is running on. A browser a few seconds fast used to see
    -- every question open already expired.
    'server_now', now(),
    'starts_at', case when pending then rm.starts_at else null end,
    'deadline', deadline,
    'reveal_at', reveal_at,
    'next_at', case when reveal_at is null then null
                    else reveal_at + interval '5 seconds' end,
    'revealing', revealing,
    'i_answered', answered,
    'question', case when qid is null then null
                     else (public.safe_questions(array[qid]) -> 0) end,
    'players', coalesce((
      select jsonb_agg(jsonb_build_object(
               'username', p.username,
               'avatar_url', p.avatar_url,
               'score', coalesce(v.pts, 0),
               'correct', coalesce(v.ok, 0),
               'is_me', rp.user_id = me,
               'is_host', rp.user_id = rm.host_id,
               'answered', qid is not null and exists (
                 select 1 from public.room_answers ra
                  where ra.room_id = rm.id and ra.user_id = rp.user_id
                    and ra.question_id = qid),
               -- true, false, or null for no answer. Null for everyone while
               -- the question is still live.
               'last_correct', case when shown_qid is null then null else (
                 select ra.is_correct from public.room_answers ra
                  where ra.room_id = rm.id and ra.user_id = rp.user_id
                    and ra.question_id = shown_qid) end
             ) order by coalesce(v.pts, 0) desc, rp.joined_at)
      from public.room_players rp
      join public.profiles p on p.id = rp.user_id
      left join (
        select ra.user_id,
               sum(ra.points)                        as pts,
               count(*) filter (where ra.is_correct) as ok
        from public.room_answers ra
        where ra.room_id = rm.id and ra.question_id = any (counted)
        group by ra.user_id
      ) v on v.user_id = rp.user_id
      where rp.room_id = rm.id), '[]'::jsonb)
  );
end;
$$;

alter function public.room_state(int) volatile;
grant execute on function public.room_state(int) to anon, authenticated;

-- ------------------------------------------------------------------ check

select p.proname,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated_ok,
       has_function_privilege('anon', p.oid, 'execute')          as anon_ok
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('reap_room', 'leave_room', 'sweep_rooms', 'room_state')
order by p.proname;
