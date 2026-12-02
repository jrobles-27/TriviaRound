-- Trivia Round — a real answer reveal between match questions.
--
-- Run after match-private.sql. Safe to run twice. Needs no new columns.
--
-- What was wrong
-- --------------
-- A question ended at its deadline and advance_room() moved on one second
-- later, so the reveal had a one-second window to appear in — and the client
-- never used it. match.js only asked room_reveal() while the clock still had
-- more than 0.4s left, which is exactly when room_reveal() returns null. The
-- answer was therefore never shown at all: the question simply changed. That
-- is the "it just skips to the next one" of the last match.
--
-- The three timestamps a question now has
-- --------------------------------------
--   deadline   round_started_at + seconds_per_question   the clock runs out
--   reveal_at  deadline + 1s                             the answer opens
--   next_at    reveal_at + 5s                            the next question
--
-- reveal_at is deliberately the same instant as the late-answer cut-off in
-- submit_room_answer(). Before, an answer arriving in the second after the
-- deadline still scored while room_reveal() had already opened, so a crafted
-- client could read the answer and then send it. One instant, both rules: a
-- question is either answerable or knowable, never both.
--
-- Scores are held back too
-- ------------------------
-- submit_room_answer() adds the points to room_players.score straight away,
-- and room_state() hands that column to everyone, so the scoreboard jumped
-- the moment somebody answered — which told the room who was right while the
-- question was still live. room_players.score is still the running total and
-- still correct; room_state() now derives what it shows from room_answers,
-- counting only questions whose reveal has opened. The board moves once, for
-- everybody, when the answer does.
--
-- Each player also carries `last_correct` while the reveal is up: true, false,
-- or null for no answer. Outside the reveal it is null for everyone, so there
-- is nothing to read early.

-- -------------------------------------------------------------- advance_room

create or replace function public.advance_room(p_room_id int, p_from_index int)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  due boolean;
begin
  select * into rm from public.rooms where id = p_room_id for update;
  if not found or rm.status <> 'playing' or rm.current_index <> p_from_index then
    return false;
  end if;

  -- Not before the reveal has had its five seconds. The deadline alone used
  -- to be enough, which left no time for anyone to see the answer.
  due := rm.round_started_at is not null
         and now() > rm.round_started_at
                     + make_interval(secs => rm.seconds_per_question)
                     + interval '1 second'
                     + interval '5 seconds';
  if not due then
    return false;
  end if;

  if rm.current_index + 1 >= coalesce(array_length(rm.question_ids, 1), 0) then
    update public.rooms
       set status = 'finished', finished_at = now(),
           round_started_at = null, updated_at = now()
     where id = rm.id;

    insert into public.match_log (room_id, players, questions)
    values (rm.id,
            (select count(*) from public.room_players where room_id = rm.id),
            coalesce(array_length(rm.question_ids, 1), 0));
  else
    update public.rooms
       set current_index = rm.current_index + 1, round_started_at = now(),
           updated_at = now()
     where id = rm.id;
  end if;

  return true;
end;
$$;

grant execute on function public.advance_room(int, int) to authenticated;

-- --------------------------------------------------------------- room_reveal

-- Opens at the late-answer cut-off rather than at the deadline, so nothing is
-- ever both answerable and knowable.
create or replace function public.room_reveal(p_room_id int)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  qid bigint;
  q public.questions;
begin
  select * into rm from public.rooms where id = p_room_id;
  if not found then
    return 'null'::jsonb;
  end if;
  if not exists (select 1 from public.room_players
                  where room_id = rm.id and user_id = auth.uid()) then
    return 'null'::jsonb;
  end if;

  if rm.status = 'playing'
     and (rm.round_started_at is null
          or now() <= rm.round_started_at
                      + make_interval(secs => rm.seconds_per_question)
                      + interval '1 second') then
    return 'null'::jsonb;
  end if;

  qid := rm.question_ids[greatest(rm.current_index, 0) + 1];
  if qid is null then
    return 'null'::jsonb;
  end if;

  select * into q from public.questions where id = qid;

  return jsonb_build_object(
    'question_id', q.id,
    'correct_index', q.correct_index,
    'explanation', q.explanation
  );
end;
$$;

grant execute on function public.room_reveal(int) to authenticated;

-- ---------------------------------------------------------------- room_state

-- Volatile, not stable: alongside the reads it stamps the caller's last_seen,
-- which is what sweep_rooms() reads to tell an abandoned room from a quiet one.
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
               sum(ra.points)                            as pts,
               count(*) filter (where ra.is_correct)     as ok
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

-- -------------------------------------------------------- submit_room_answer

-- Unchanged but for the comment: the cut-off below and room_reveal()'s gate
-- are the same instant on purpose, and changing one without the other re-opens
-- the window where an answer could be both known and scored.
create or replace function public.submit_room_answer(
  p_room_id int, p_question_id bigint, p_choice smallint, p_ms int default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  q public.questions;
  ok boolean;
  pts int := 0;
  speed numeric;
begin
  select * into rm from public.rooms where id = p_room_id;
  if not found or rm.status <> 'playing' then
    raise exception 'That round is not running.' using errcode = '22023';
  end if;
  if not exists (select 1 from public.room_players
                  where room_id = rm.id and user_id = auth.uid()) then
    raise exception 'You are not in that room.' using errcode = '42501';
  end if;

  -- Belt and braces with room_state() withholding the question: nothing is
  -- answerable before the countdown ends.
  if rm.round_started_at is not null and now() < rm.round_started_at then
    raise exception 'The round has not started yet.' using errcode = '22023';
  end if;

  if rm.question_ids[rm.current_index + 1] <> p_question_id then
    raise exception 'That is not the current question.' using errcode = '22023';
  end if;
  if exists (select 1 from public.room_answers
              where room_id = rm.id and user_id = auth.uid()
                and question_id = p_question_id) then
    raise exception 'Already answered.' using errcode = '23505';
  end if;

  -- The clock is the server's. A late answer scores nothing however fast the
  -- client claims to have been. The same instant opens room_reveal().
  if now() >= rm.round_started_at
              + make_interval(secs => rm.seconds_per_question)
              + interval '1 second' then
    p_choice := null;
  end if;

  select * into q from public.questions where id = p_question_id;
  ok := p_choice is not null and p_choice = q.correct_index;

  if ok then
    speed := greatest(0, least(1, 1 - (coalesce(p_ms, rm.seconds_per_question * 1000)::numeric
                                       / (rm.seconds_per_question * 1000))));
    pts := 60 + round(40 * speed);
  end if;

  insert into public.room_answers
    (room_id, user_id, question_id, chosen_index, is_correct, points, ms_taken)
  values (rm.id, auth.uid(), p_question_id, p_choice, ok, pts, p_ms);

  -- Still the running total; room_state() just does not show the part of it
  -- that belongs to a question still in play.
  update public.room_players
     set score = score + pts,
         correct_count = correct_count + (case when ok then 1 else 0 end),
         last_seen = now()
   where room_id = rm.id and user_id = auth.uid();

  return jsonb_build_object('accepted', true);
end;
$$;

grant execute on function public.submit_room_answer(int, bigint, smallint, int) to authenticated;

-- ------------------------------------------------------------------- check

select p.proname,
       case p.provolatile when 'v' then 'volatile'
                          when 's' then 'stable'
                          when 'i' then 'immutable' end as volatility,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated_ok
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('room_state', 'room_reveal', 'advance_room', 'submit_room_answer')
order by p.proname;
