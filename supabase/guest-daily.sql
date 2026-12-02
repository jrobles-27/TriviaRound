-- Trivia Round — let a visitor play the daily round without an account.
--
-- Run after daily-no-reuse.sql and revoke-internals.sql. Safe to run twice.
--
-- Asking for a Google sign-in before the first question is the most expensive
-- thing on the site: it is a decision, and it comes before the visitor has any
-- reason to make one. So the daily round is open. Nothing about a guest round
-- is written down — no attempt row, no answers, no streak, no leaderboard
-- place — which is both the point and the reason to sign in afterwards.
--
-- Two functions, and they are deliberately small:
--
--   guest_daily()            today's ten questions, no answers, no attempt
--   grade_daily_question()   grades one answer and says nothing else
--
-- grade_daily_question() is the part worth being careful about. It will only
-- grade a question that is in today's daily set, so it cannot be used to walk
-- the bank: at worst it tells you about the same ten questions a guest is
-- being shown anyway. It is granted to `anon` and revoked from PUBLIC, so a
-- signed-in player's own round still has to go through submit_answer(), which
-- records it and allows one answer per question.
--
-- What it does not do, and cannot: stop someone opening a private window,
-- learning today's ten answers four requests at a time, and then signing in
-- to score ten out of ten. Any endpoint that grades an answer for a caller
-- with no identity can be asked the same question four times. The daily board
-- rests on people not wanting to do that, as it did before — a signed-in
-- player could already read the answers by playing — but it is now cheaper,
-- and that is the price of an open round.

-- ---------------------------------------------------------------- the round

create or replace function public.guest_daily()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  d date := public.today_manila();
  ds public.daily_sets;
begin
  ds := public.build_daily_set(d);

  return jsonb_build_object(
    'guest', true,
    'play_date', d,
    'attempt_id', null,
    'answered', 0,
    'score', 0,
    'finished', false,
    'questions', public.safe_questions(ds.question_ids)
  );
end;
$$;

revoke all on function public.guest_daily() from public;
grant execute on function public.guest_daily() to anon, authenticated;

-- --------------------------------------------------------------- the grading

/**
 * Grades one answer to one of today's daily questions and records nothing.
 * Scoring matches submit_answer(): 60 flat plus up to 40 that decays to
 * nothing over 30 seconds, so a guest sees the same numbers a member would.
 */
create or replace function public.grade_daily_question(
  p_question_id bigint,
  p_choice smallint,
  p_ms int default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  q public.questions;
  ok boolean;
  pts int := 0;
  speed numeric;
begin
  -- The whole of the restriction. Today's ten and nothing else.
  if not exists (
    select 1 from public.daily_sets ds
     where ds.play_date = public.today_manila()
       and p_question_id = any (ds.question_ids)
  ) then
    raise exception 'That question is not in today''s round.' using errcode = '22023';
  end if;

  select * into q from public.questions where id = p_question_id;
  if not found then
    raise exception 'No such question.' using errcode = '22023';
  end if;

  ok := p_choice is not null and p_choice = q.correct_index;

  if ok then
    speed := greatest(0, least(1, 1 - (coalesce(p_ms, 30000)::numeric / 30000)));
    pts := 60 + round(40 * speed);
  end if;

  return jsonb_build_object(
    'is_correct', ok,
    'correct_index', q.correct_index,
    'explanation', q.explanation,
    'points', pts,
    'guest', true
  );
end;
$$;

-- Two revokes, for two different reasons, and both are needed.
--
-- Postgres grants EXECUTE on a new function to PUBLIC, which every role
-- inherits — that is what revoke-internals.sql is about. On top of that, this
-- project carries Supabase's default privileges, which grant EXECUTE on new
-- functions in `public` to anon, authenticated and service_role *by name*.
-- A named grant is not a PUBLIC grant, so revoking from PUBLIC alone left
-- `authenticated=X/postgres` sitting in the ACL and the function wide open.
-- Checked with has_function_privilege(), which is the only way to be sure.
revoke all on function public.grade_daily_question(bigint, smallint, int)
  from public, authenticated;
grant execute on function public.grade_daily_question(bigint, smallint, int) to anon;

-- ------------------------------------------------------------------- check

select p.proname,
       has_function_privilege('anon', p.oid, 'execute')          as anon_ok,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated_ok
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('guest_daily', 'grade_daily_question')
order by p.proname;
