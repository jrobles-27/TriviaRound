-- Trivia Round — Random and Sprint.
--
-- Run after schema.sql, seed.sql, match.sql, content.sql, admin.sql,
-- country.sql. Safe to run twice.
--
-- Three modes now:
--
--   daily   ten fixed questions, same for everyone, one attempt a day,
--           drawn from questions no daily round has ever used.
--   random  endless. Serves questions this player has never answered; once
--           the bank is exhausted it comes round again, oldest first.
--   sprint  sixty seconds, as many as you can. The clock lives on the server
--           as attempts.ends_at, so a doctored browser clock buys nothing.
--
-- Random and Sprint both grow attempts.question_ids as they go, one id at a
-- time, which is what lets submit_answer() stay exactly as it was: it checks
-- that the question belongs to the attempt, and by then it does.

-- ------------------------------------------------------------- the shape

alter table public.attempts drop constraint if exists attempts_mode_check;
alter table public.attempts add constraint attempts_mode_check
  check (mode in ('free', 'daily', 'match', 'random', 'sprint'));

-- The server's own deadline. Null for every mode but sprint.
alter table public.attempts add column if not exists ends_at timestamptz;

alter table public.profiles add column if not exists sprint_best int not null default 0;

-- "Which questions has this player seen?" reads answers by question across
-- all of their attempts, and neither side of that join was indexed.
create index if not exists answers_question_idx on public.answers (question_id);
create index if not exists attempts_user_mode_idx on public.attempts (user_id, mode);

-- --------------------------------------------------------- picking a question

/**
 * The next question for a player: one they have never answered, or failing
 * that the one they answered longest ago.
 *
 * Both cases are the same query. A question the player has never answered
 * has no row in `seen`, so last_seen is null, and `nulls first` puts all of
 * those ahead of everything they have seen. No branch, no second pass, and
 * the recycling order is the least recently played rather than random.
 */
create or replace function public.pick_question(
  p_user uuid,
  p_exclude bigint[] default '{}',
  p_category text default null
)
returns bigint
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select q.id
  from public.questions q
  join public.categories c on c.id = q.category_id
  left join (
    select an.question_id, max(an.answered_at) as last_seen
    from public.answers an
    join public.attempts at on at.id = an.attempt_id
    where at.user_id = p_user
    group by an.question_id
  ) seen on seen.question_id = q.id
  where q.status = 'live'
    and not (q.id = any (coalesce(p_exclude, '{}')))
    and (p_category is null or p_category = '' or c.slug = lower(trim(p_category)))
  order by seen.last_seen nulls first, random()
  limit 1;
$$;

revoke all on function public.pick_question(uuid, bigint[], text) from anon, authenticated;

/** How much of the bank this player has not answered yet. */
create or replace function public.my_unseen_count()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'unseen', count(*) filter (where seen.question_id is null),
    'live', count(*)
  )
  from public.questions q
  left join (
    select distinct an.question_id
    from public.answers an
    join public.attempts at on at.id = an.attempt_id
    where at.user_id = auth.uid()
  ) seen on seen.question_id = q.id
  where q.status = 'live';
$$;

grant execute on function public.my_unseen_count() to authenticated;

-- ------------------------------------------------------------------ random

create or replace function public.start_random(p_category text default null)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  a public.attempts;
  qid bigint;
begin
  if auth.uid() is null then
    raise exception 'Sign in to play.' using errcode = '28000';
  end if;

  qid := public.pick_question(auth.uid(), '{}', p_category);
  if qid is null then
    raise exception 'There are no live questions in that category.' using errcode = '22023';
  end if;

  insert into public.attempts (user_id, mode, question_ids)
  values (auth.uid(), 'random', array[qid])
  returning * into a;

  return jsonb_build_object(
    'attempt_id', a.id,
    'mode', 'random',
    'questions', public.safe_questions(array[qid]),
    'seen', public.my_unseen_count()
  );
end;
$$;

grant execute on function public.start_random(text) to authenticated;

-- ------------------------------------------------------------------ sprint

create or replace function public.start_sprint(p_seconds int default 60)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  a public.attempts;
  qid bigint;
  secs int := least(greatest(coalesce(p_seconds, 60), 15), 300);
begin
  if auth.uid() is null then
    raise exception 'Sign in to play.' using errcode = '28000';
  end if;

  qid := public.pick_question(auth.uid(), '{}', null);
  if qid is null then
    raise exception 'There are no live questions.' using errcode = '22023';
  end if;

  insert into public.attempts (user_id, mode, question_ids, ends_at)
  values (auth.uid(), 'sprint', array[qid], now() + make_interval(secs => secs))
  returning * into a;

  return jsonb_build_object(
    'attempt_id', a.id,
    'mode', 'sprint',
    'ends_at', a.ends_at,
    'server_now', now(),
    'seconds', secs,
    'personal_best', (select sprint_best from public.profiles where id = auth.uid()),
    'questions', public.safe_questions(array[qid])
  );
end;
$$;

grant execute on function public.start_sprint(int) to authenticated;

/**
 * Close a sprint and bank the personal record.
 *
 * The record counts CORRECT answers, not answers. Counting attempts would
 * make the best strategy hammering the same option as fast as the network
 * allows, which is not a trivia game. Both numbers are on the attempt, so
 * this is one line to change if you disagree.
 */
create or replace function public.finish_sprint(p_attempt_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  a public.attempts;
  best int;
  is_record boolean := false;
begin
  select * into a from public.attempts
   where id = p_attempt_id and user_id = auth.uid() and mode = 'sprint';
  if not found then
    raise exception 'Sprint not found.' using errcode = '42501';
  end if;

  if a.finished_at is null then
    update public.attempts set finished_at = now() where id = a.id returning * into a;
  end if;

  select sprint_best into best from public.profiles where id = auth.uid();

  if a.correct_count > coalesce(best, 0) then
    update public.profiles set sprint_best = a.correct_count where id = auth.uid();
    best := a.correct_count;
    is_record := true;
  end if;

  return jsonb_build_object(
    'answered', a.answered_count,
    'correct', a.correct_count,
    'score', a.score,
    'personal_best', best,
    'is_record', is_record
  );
end;
$$;

grant execute on function public.finish_sprint(bigint) to authenticated;

-- ------------------------------------------------- the next one, either mode

/**
 * Append the next question to a running random or sprint attempt.
 *
 * The id is added to attempts.question_ids before the question is returned,
 * so submit_answer()'s "is this question part of this round?" check passes
 * without knowing anything about endless modes.
 */
create or replace function public.next_question(
  p_attempt_id bigint,
  p_category text default null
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
  if a.finished_at is not null then
    raise exception 'This round is already finished.' using errcode = '22023';
  end if;

  -- The sprint clock is the server's, not the browser's.
  if a.ends_at is not null and now() >= a.ends_at then
    return jsonb_build_object('time_up', true);
  end if;

  -- The category is not stored on the attempt; the client sends it back so a
  -- category run keeps serving that category.
  qid := public.pick_question(auth.uid(), a.question_ids, p_category);
  if qid is null then
    raise exception 'There are no live questions in that category.' using errcode = '22023';
  end if;

  update public.attempts
     set question_ids = array_append(question_ids, qid)
   where id = a.id;

  return jsonb_build_object(
    'time_up', false,
    'questions', public.safe_questions(array[qid]),
    'ends_at', a.ends_at,
    'server_now', now()
  );
end;
$$;

grant execute on function public.next_question(bigint, text) to authenticated;

-- ------------------------------------------------- grading, with a deadline

/**
 * Unchanged from schema.sql except for the sprint deadline: an answer that
 * arrives after attempts.ends_at is refused. The scoring is the same 60 flat
 * plus up to 40 that decays to nothing over 30 seconds — there is no longer
 * a countdown in the browser, so that bonus rewards knowing the answer
 * rather than racing a clock.
 */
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
    'explanation', q.explanation,
    'points', pts
  );
end;
$$;

grant execute on function public.submit_answer(bigint, bigint, smallint, int) to authenticated;

-- ------------------------------------------------------------------ check

select
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in ('pick_question','my_unseen_count','start_random',
                        'start_sprint','finish_sprint','next_question')) as new_functions,
  (select count(*) from information_schema.columns
    where table_name = 'attempts' and column_name = 'ends_at') as attempts_ends_at,
  (select count(*) from information_schema.columns
    where table_name = 'profiles' and column_name = 'sprint_best') as profiles_sprint_best;
