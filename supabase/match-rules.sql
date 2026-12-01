-- Trivia Round — match rooms: the clock decides, and the host picks subjects.
--
-- Run after match.sql and profile.sql. Safe to run twice. Run
-- revoke-internals.sql afterwards.
--
-- Three changes, all of them about the same thing: a round is a shared clock,
-- not a race to finish.
--
-- 1. advance_room() used to move on as soon as everybody had answered. With
--    two players that turns a 15-second question into however long the slower
--    one takes, and the reveal lands while someone is still reading. Now only
--    the deadline advances it.
--
-- 2. submit_room_answer() used to hand back correct_index and the
--    explanation the instant you answered, so the first player to answer knew
--    the answer while the question was still live for everyone else. It now
--    confirms the answer was taken and nothing more.
--
-- 3. room_state() carries a `reveal` object instead, and only once the
--    question's deadline has passed. The answer becomes knowable at the same
--    moment for everyone in the room.

alter table public.rooms add column if not exists categories text[] not null default '{}';

-- A finished room is reset and reused, so rooms.finished_at is not a history.
-- This is: one row per completed match, for the statistics page.
create table if not exists public.match_log (
  id          bigserial primary key,
  room_id     int not null,
  players     int not null,
  questions   int not null,
  finished_at timestamptz not null default now()
);

alter table public.match_log enable row level security;

drop policy if exists match_log_read on public.match_log;
create policy match_log_read on public.match_log for select using (true);

grant select on public.match_log to anon, authenticated;

-- ------------------------------------------------------------ configure_room

drop function if exists public.configure_room(int, int, int);

create or replace function public.configure_room(
  p_room_id int,
  p_questions int,
  p_seconds int,
  p_categories text[] default '{}'
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  clean text[];
begin
  -- Unknown slugs are dropped rather than rejected: an empty array already
  -- means "everything", so a typo quietly widens the round instead of
  -- stopping the host from starting it.
  select coalesce(array_agg(c.slug), '{}') into clean
  from public.categories c
  where c.slug = any (coalesce(p_categories, '{}'));

  update public.rooms
     set question_count = least(greatest(p_questions, 5), 20),
         seconds_per_question = least(greatest(p_seconds, 5), 30),
         categories = clean,
         updated_at = now()
   where id = p_room_id and host_id = auth.uid() and status = 'open';

  if not found then
    raise exception 'Only the host can set this up, and only before the round starts.'
      using errcode = '42501';
  end if;
end;
$$;

grant execute on function public.configure_room(int, int, int, text[]) to authenticated;

-- ---------------------------------------------------------------- start_room

create or replace function public.start_room(p_room_id int)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  ids bigint[];
begin
  select * into rm from public.rooms
   where id = p_room_id and host_id = auth.uid() and status = 'open' for update;
  if not found then
    raise exception 'Only the host can start the round.' using errcode = '42501';
  end if;

  select array_agg(id) into ids from (
    select q.id
    from public.questions q
    join public.categories c on c.id = q.category_id
    where q.status = 'live'
      and (cardinality(rm.categories) = 0 or c.slug = any (rm.categories))
    order by random()
    limit rm.question_count
  ) s;

  if ids is null or array_length(ids, 1) < 1 then
    raise exception 'No live questions in those categories.' using errcode = '22023';
  end if;

  update public.rooms
     set status = 'playing', question_ids = ids, current_index = 0,
         round_started_at = now(), updated_at = now()
   where id = rm.id;
end;
$$;

grant execute on function public.start_room(int) to authenticated;

-- -------------------------------------------------------------- advance_room

create or replace function public.advance_room(p_room_id int, p_from_index int)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  expired boolean;
begin
  select * into rm from public.rooms where id = p_room_id for update;
  if not found or rm.status <> 'playing' or rm.current_index <> p_from_index then
    return false;
  end if;

  -- The deadline, and only the deadline. Everyone having answered is not a
  -- reason to cut the question short: the people who answered early are
  -- reading, and the reveal has to land on all of them at once.
  expired := now() > rm.round_started_at
                     + make_interval(secs => rm.seconds_per_question)
                     + interval '1 second';
  if not expired then
    return false;
  end if;

  if rm.current_index + 1 >= coalesce(array_length(rm.question_ids, 1), 0) then
    update public.rooms
       set status = 'finished', finished_at = now(), round_started_at = null, updated_at = now()
     where id = rm.id;

    insert into public.match_log (room_id, players, questions)
    values (rm.id,
            (select count(*) from public.room_players where room_id = rm.id),
            coalesce(array_length(rm.question_ids, 1), 0));
  else
    update public.rooms
       set current_index = rm.current_index + 1, round_started_at = now(), updated_at = now()
     where id = rm.id;
  end if;

  return true;
end;
$$;

grant execute on function public.advance_room(int, int) to authenticated;

-- -------------------------------------------------------- submit_room_answer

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
  if not exists (select 1 from public.room_players where room_id = rm.id and user_id = auth.uid()) then
    raise exception 'You are not in that room.' using errcode = '42501';
  end if;
  if rm.question_ids[rm.current_index + 1] <> p_question_id then
    raise exception 'That is not the current question.' using errcode = '22023';
  end if;
  if exists (select 1 from public.room_answers
              where room_id = rm.id and user_id = auth.uid() and question_id = p_question_id) then
    raise exception 'Already answered.' using errcode = '23505';
  end if;

  -- The clock is the server's. A late answer scores nothing however fast the
  -- client claims to have been.
  if now() > rm.round_started_at + make_interval(secs => rm.seconds_per_question) + interval '1 second' then
    p_choice := null;
  end if;

  select * into q from public.questions where id = p_question_id;
  ok := p_choice is not null and p_choice = q.correct_index;

  if ok then
    speed := greatest(0, least(1, 1 - (coalesce(p_ms, rm.seconds_per_question * 1000)::numeric
                                       / (rm.seconds_per_question * 1000))));
    pts := 60 + round(40 * speed);
  end if;

  insert into public.room_answers (room_id, user_id, question_id, chosen_index, is_correct, points, ms_taken)
  values (rm.id, auth.uid(), p_question_id, p_choice, ok, pts, p_ms);

  -- Deliberately says nothing about whether it was right. Telling the first
  -- player to answer that they were wrong, while the question is still live
  -- for everybody else, is the leak this whole file is about. room_state()
  -- reveals it once the deadline passes.
  return jsonb_build_object('accepted', true);
end;
$$;

grant execute on function public.submit_room_answer(int, bigint, smallint, int) to authenticated;

-- ----------------------------------------------------------- the reveal

/**
 * The answer to a room's current question, once it is fair to know it:
 * the deadline has passed, or the match is over. Null before that.
 */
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
  if not exists (select 1 from public.room_players where room_id = rm.id and user_id = auth.uid()) then
    return 'null'::jsonb;
  end if;

  if rm.status = 'playing'
     and now() <= rm.round_started_at + make_interval(secs => rm.seconds_per_question) then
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

-- ------------------------------------------------------------- site stats

create or replace function public.site_stats()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'players', (select count(*) from public.profiles),
    'questions', (select count(*) from public.questions where status = 'live'),
    'categories', (select count(*) from public.categories),
    'matches', (select count(*) from public.match_log),
    'rounds_played', (select count(*) from public.attempts where finished_at is not null),
    'answers', (select count(*) from public.answers),
    'accuracy', (select case when count(*) = 0 then null
                             else round(count(*) filter (where is_correct)::numeric
                                        / count(*) * 100, 1) end
                   from public.answers),
    'daily_rounds', (select count(*) from public.daily_sets),
    'by_category', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'slug', slug, 'name', name, 'questions', live,
               'answered', n,
               'accuracy', case when n = 0 then null else round(ok::numeric / n * 100, 1) end
             ) order by name), '[]'::jsonb)
      from (
        select c.slug, c.name,
               (select count(*) from public.questions q2
                 where q2.category_id = c.id and q2.status = 'live') as live,
               count(an.id)                               as n,
               count(an.id) filter (where an.is_correct)  as ok
        from public.categories c
        left join public.questions q on q.category_id = c.id
        left join public.answers an on an.question_id = q.id
        group by c.id, c.slug, c.name
      ) s
    )
  );
$$;

grant execute on function public.site_stats() to anon, authenticated;

-- ------------------------------------------- daily: say how many were right

create or replace function public.start_daily()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  d date := public.today_manila();
  ds public.daily_sets;
  a public.attempts;
begin
  if auth.uid() is null then
    raise exception 'Sign in to play the daily round.' using errcode = '28000';
  end if;

  ds := public.build_daily_set(d);

  select * into a from public.attempts
   where user_id = auth.uid() and mode = 'daily' and play_date = d;

  if not found then
    insert into public.attempts (user_id, mode, play_date, question_ids)
    values (auth.uid(), 'daily', d, ds.question_ids)
    returning * into a;
  end if;

  return jsonb_build_object(
    'attempt_id', a.id,
    'answered', a.answered_count,
    'correct', a.correct_count,   -- "7 of 10 correct" beats "10 of 10 answered"
    'score', a.score,
    'finished', a.finished_at is not null,
    'questions', public.safe_questions(a.question_ids)
  );
end;
$$;

grant execute on function public.start_daily() to authenticated;

select
  (select count(*) from information_schema.columns
    where table_name = 'rooms' and column_name = 'categories') as rooms_categories,
  (select count(*) from information_schema.tables
    where table_name = 'match_log') as match_log,
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'room_reveal') as room_reveal;
