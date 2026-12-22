-- Trivia Round — the end-of-sprint "Could not fetch the next question" bug.
--
-- Run after modes.sql. Part of the run order.
--
-- What happened:
--
--   1. The player answers with a fraction of a second left. submit_answer()
--      succeeds, because the round is still live.
--   2. play.js schedules the next question 650 ms later, to leave the answer
--      marks on screen for a moment.
--   3. The clock runs out inside that window. The page calls finish_sprint(),
--      which sets attempts.finished_at.
--   4. The 650 ms timer fires and asks for one more question.
--   5. next_question() found finished_at set and raised "This round is
--      already finished", which the page showed as "Could not fetch the next
--      question" -- in place of the result screen the player had earned.
--
-- The browser is being fixed too (play.js stops the pending fetch the moment
-- the sprint ends), but the race is inherent: a request already on the wire
-- when finish_sprint() commits cannot be called back, and a slow connection
-- widens the window arbitrarily. So the server stops treating a late question
-- request as an error. Asking for one more question after the round ended is
-- an ordinary thing for a browser to do, and the honest answer is "the round
-- is over", not a failure.
--
-- Reproduced before the fix, in a rolled-back block:
--   started attempt 784; next while live: time_up=false; finished;
--   next after finish RAISED: This round is already finished.

-- The live signature is (bigint, text[]), from profile.sql, not the (bigint,
-- text) one in modes.sql -- profile.sql replaced it when Random learned to
-- take several categories. Writing this against modes.sql created a second
-- overload instead of replacing the real one, which is the exact ambiguity
-- profile.sql warns about a few lines above its own drop. This drop clears
-- that stray overload; it is a no-op on a database that never had it.
drop function if exists public.next_question(bigint, text);

create or replace function public.next_question(
  p_attempt_id bigint,
  p_categories text[] default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  a public.attempts;
  qid bigint;
begin
  select * into a from public.attempts
   where id = p_attempt_id and user_id = auth.uid();
  if not found then
    raise exception 'Attempt not found.' using errcode = '42501';
  end if;
  if a.mode not in ('random', 'sprint') then
    raise exception 'That mode has a fixed set of questions.' using errcode = '22023';
  end if;

  -- The round is over. This is a race, not a mistake: the page asked for one
  -- more question just as the round was being closed. Say so plainly and let
  -- the page show the result screen the player earned.
  if a.finished_at is not null then
    return jsonb_build_object('time_up', true, 'already_finished', true);
  end if;

  -- The sprint clock is the server's, not the browser's.
  if a.ends_at is not null and now() >= a.ends_at then
    return jsonb_build_object('time_up', true, 'already_finished', false);
  end if;

  qid := public.pick_question(auth.uid(), a.question_ids, p_categories);
  if qid is null then
    raise exception 'No live questions in those categories.' using errcode = '22023';
  end if;

  update public.attempts
     set question_ids = array_append(question_ids, qid)
   where id = a.id;

  return jsonb_build_object(
    'time_up', false,
    'already_finished', false,
    'questions', public.safe_questions(array[qid]),
    'ends_at', a.ends_at,
    'server_now', now()
  );
end;
$$;

grant execute on function public.next_question(bigint, text[]) to authenticated;

-- The same race reaches submit_answer(): an answer already on the wire when
-- finish_sprint() commits used to raise "This round is already finished",
-- which left the page stuck with its options disabled and no way on. A sprint
-- answer that lands after the round closed is simply too late, which is what
-- the deadline already says, so it now raises the deadline's own message and
-- the page ends the round the way it does for any late answer.
--
-- Only the sprint is treated this way. A finished daily or random attempt
-- getting an answer is a real bug worth hearing about, so it still raises.
create or replace function public.submit_answer(
  p_attempt_id bigint,
  p_question_id bigint,
  p_choice smallint,
  p_ms int default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  a public.attempts;
  q public.questions;
  ok boolean;
  pts int := 0;
  speed numeric;
begin
  select * into a from public.attempts
   where id = p_attempt_id and user_id = auth.uid();
  if not found then
    raise exception 'Attempt not found.' using errcode = '42501';
  end if;
  if a.finished_at is not null then
    if a.mode = 'sprint' then
      raise exception 'Time is up.' using errcode = '22023';
    end if;
    raise exception 'This round is already finished.' using errcode = '22023';
  end if;
  if a.ends_at is not null and now() >= a.ends_at then
    raise exception 'Time is up.' using errcode = '22023';
  end if;
  if not (p_question_id = any (a.question_ids)) then
    raise exception 'That question is not part of this round.' using errcode = '22023';
  end if;
  if exists (select 1 from public.answers where attempt_id = a.id and question_id = p_question_id) then
    raise exception 'Already answered.' using errcode = '23505';
  end if;

  select * into q from public.questions where id = p_question_id;

  ok := p_choice is not null and p_choice = q.correct_index;

  if ok then
    speed := greatest(0, least(1, 1 - (coalesce(p_ms, 30000)::numeric / 30000)));
    pts := 60 + round(40 * speed);
  end if;

  insert into public.answers (attempt_id, question_id, chosen_index, is_correct, points, ms_taken)
  values (a.id, p_question_id, p_choice, ok, pts, p_ms);

  update public.attempts
     set answered_count = answered_count + 1,
         correct_count  = correct_count + (case when ok then 1 else 0 end),
         score          = score + pts
   where id = a.id;

  return jsonb_build_object(
    'is_correct', ok,
    'correct_index', q.correct_index,
    'points', pts,
    'explanation', q.explanation
  );
end;
$$;

grant execute on function public.submit_answer(bigint, bigint, smallint, int) to authenticated;

select 'next_question and submit_answer replaced' as done;
