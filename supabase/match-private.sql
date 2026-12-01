-- Trivia Round — private rooms, a two-player minimum, and a ten-second start.
--
-- Run after match-rules.sql and room-recycle.sql. Safe to run twice.
--
-- 1. A host can put a password on a room. The hash lives in its own table
--    rather than a column of `rooms`: rooms_read is `using (true)` and rooms
--    is in the realtime publication, so anything stored there is readable by
--    every client and pushed to them as it changes. public.room_pass has RLS
--    on and no policies at all, which means nobody reads it but the
--    SECURITY DEFINER functions below.
--
-- 2. A round needs two players. start_room() was happy to run one, which is
--    a solo round with a countdown and a scoreboard of one.
--
-- 3. The round begins ten seconds after the host presses the button. The
--    question is not sent during those ten seconds — the speed bonus is
--    measured in the browser, so an early copy of the question would be
--    worth real points to anyone who looked.

alter table public.rooms add column if not exists starts_at timestamptz;

-- No policies, no grants: not readable by anon or authenticated at all.
create table if not exists public.room_pass (
  room_id   int primary key references public.rooms(id) on delete cascade,
  pass_hash text not null,
  set_at    timestamptz not null default now()
);

alter table public.room_pass enable row level security;

-- RLS with no policies already denies every read to anon and authenticated,
-- but Supabase grants ALL on new public tables to both by default and a
-- grant that does nothing today is a grant that does something the day a
-- policy gets added by mistake.
revoke all on table public.room_pass from anon, authenticated;

/**
 * Salted hash of a room password. The room code is the salt, so the same
 * password in two rooms does not produce the same hash. Internal: no client
 * has any reason to call it.
 */
create or replace function public.room_pass_hash(p_code text, p_pass text)
returns text
language sql
immutable
set search_path = public, pg_temp
as $$
  select case
    when p_pass is null or btrim(p_pass) = '' then null
    else encode(sha256(convert_to('trivia-round/' || p_code || '/' || btrim(p_pass),
                                  'utf8')), 'hex')
  end;
$$;

revoke all on function public.room_pass_hash(text, text) from public, anon, authenticated;

-- ----------------------------------------------------------------- reset

-- Also clears the password, the countdown and the categories. A recycled room
-- kept the last host's categories, so the next host's "everything" was
-- quietly whatever the previous one had ticked.
create or replace function public.reset_room(p_room_id int)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  delete from public.room_answers where room_id = p_room_id;
  delete from public.room_players where room_id = p_room_id;
  delete from public.room_pass    where room_id = p_room_id;
  update public.rooms
     set status = 'open', host_id = null, question_ids = '{}',
         current_index = 0, round_started_at = null, starts_at = null,
         finished_at = null, categories = '{}',
         question_count = 10, seconds_per_question = 20, updated_at = now()
   where id = p_room_id;
$$;

revoke all on function public.reset_room(int) from public, anon, authenticated;

-- ------------------------------------------------------------- list_rooms

-- Gains `locked`. The return type changes, so the old one has to go first.
drop function if exists public.list_rooms();

create or replace function public.list_rooms()
returns table (
  id int, code text, status text, players int, capacity int,
  question_count int, seconds_per_question int, host text, locked boolean
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  return query
    select rm.id, rm.code, rm.status,
           (select count(*)::int from public.room_players rp where rp.room_id = rm.id),
           10,
           rm.question_count, rm.seconds_per_question,
           (select p.username from public.profiles p where p.id = rm.host_id),
           exists (select 1 from public.room_pass rpw where rpw.room_id = rm.id)
    from public.rooms rm
    order by rm.id;
end;
$$;

grant execute on function public.list_rooms() to anon, authenticated;

-- --------------------------------------------------------- configure_room

-- Both older shapes go: left in place, PostgREST cannot tell which one a
-- four-argument call means.
drop function if exists public.configure_room(int, int, int);
drop function if exists public.configure_room(int, int, int, text[]);

create or replace function public.configure_room(
  p_room_id int,
  p_questions int,
  p_seconds int,
  p_categories text[] default '{}',
  p_password text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  clean text[];
  h text;
begin
  select * into rm from public.rooms
   where id = p_room_id and host_id = auth.uid() and status = 'open' for update;
  if not found then
    raise exception 'Only the host can set this up, and only before the round starts.'
      using errcode = '42501';
  end if;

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
   where id = rm.id;

  -- null leaves the password alone, so the host can change the categories
  -- without resending it. An empty string is how the lock comes off.
  if p_password is not null then
    h := public.room_pass_hash(rm.code, p_password);
    if h is null then
      delete from public.room_pass where room_id = rm.id;
    else
      insert into public.room_pass (room_id, pass_hash) values (rm.id, h)
      on conflict (room_id) do update set pass_hash = excluded.pass_hash, set_at = now();
    end if;
  end if;
end;
$$;

grant execute on function public.configure_room(int, int, int, text[], text) to authenticated;

-- -------------------------------------------------------------- join_room

drop function if exists public.join_room(int);

create or replace function public.join_room(p_room_id int, p_password text default null)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  want text;
  n int;
begin
  if auth.uid() is null then
    raise exception 'Sign in to join a room.' using errcode = '28000';
  end if;

  perform public.sweep_rooms();

  select * into rm from public.rooms where id = p_room_id for update;
  if not found then
    raise exception 'No such room.' using errcode = '22023';
  end if;

  -- Already in. A reload asks again on every page load, and asking for the
  -- password a second time would be absurd.
  if exists (select 1 from public.room_players
              where room_id = rm.id and user_id = auth.uid()) then
    update public.room_players set last_seen = now()
     where room_id = rm.id and user_id = auth.uid();
    return jsonb_build_object('room_id', rm.id,
      'is_host', rm.host_id = auth.uid(), 'rejoined', true);
  end if;

  if rm.status <> 'open' then
    raise exception 'That round has already started.' using errcode = '22023';
  end if;

  select pass_hash into want from public.room_pass where room_id = rm.id;
  if want is not null then
    -- 28P01 is how the page knows to ask for the password rather than show a
    -- red bar: the two cases read differently to a player.
    if p_password is null or btrim(p_password) = '' then
      raise exception 'This room has a password.' using errcode = '28P01';
    end if;
    if public.room_pass_hash(rm.code, p_password) is distinct from want then
      raise exception 'That password is not right.' using errcode = '28P01';
    end if;
  end if;

  select count(*) into n from public.room_players where room_id = rm.id;
  if n >= 10 then
    raise exception 'That room is full.' using errcode = '22023';
  end if;

  insert into public.room_players (room_id, user_id) values (rm.id, auth.uid());

  if rm.host_id is null then
    update public.rooms set host_id = auth.uid(), updated_at = now() where id = rm.id;
  else
    update public.rooms set updated_at = now() where id = rm.id;
  end if;

  return jsonb_build_object('room_id', rm.id,
    'is_host', coalesce(rm.host_id, auth.uid()) = auth.uid(), 'rejoined', false);
end;
$$;

grant execute on function public.join_room(int, text) to authenticated;

-- ------------------------------------------------------------- start_room

create or replace function public.start_room(p_room_id int)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  ids bigint[];
  n int;
begin
  select * into rm from public.rooms
   where id = p_room_id and host_id = auth.uid() and status = 'open' for update;
  if not found then
    raise exception 'Only the host can start the round.' using errcode = '42501';
  end if;

  select count(*) into n from public.room_players where room_id = rm.id;
  if n < 2 then
    raise exception 'A match needs at least two players.' using errcode = '22023';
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

  -- The countdown is one timestamp in the future. round_started_at is already
  -- the first question's clock, the scoring cut-off and what advance_room()
  -- keys off, so setting it ten seconds ahead delays all three at once.
  update public.rooms
     set status = 'playing', question_ids = ids, current_index = 0,
         starts_at = now() + interval '10 seconds',
         round_started_at = now() + interval '10 seconds',
         updated_at = now()
   where id = rm.id;
end;
$$;

grant execute on function public.start_room(int) to authenticated;

-- ------------------------------------------------------------- room_state

-- Volatile, not stable: alongside the reads this stamps the caller's
-- last_seen, which is what sweep_rooms() uses to tell an abandoned room from
-- a quiet one.
create or replace function public.room_state(p_room_id int)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  qid bigint;
  me uuid := auth.uid();
  answered boolean := false;
  pending boolean := false;
begin
  select * into rm from public.rooms where id = p_room_id;
  if not found then
    raise exception 'No such room.' using errcode = '22023';
  end if;

  pending := rm.status = 'playing'
             and rm.starts_at is not null
             and now() < rm.starts_at;

  if rm.status = 'playing' and not pending
     and array_length(rm.question_ids, 1) > rm.current_index then
    qid := rm.question_ids[rm.current_index + 1];
    select exists (
      select 1 from public.room_answers
       where room_id = rm.id and user_id = me and question_id = qid
    ) into answered;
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
    'total', coalesce(array_length(rm.question_ids, 1), rm.question_count),
    'index', rm.current_index,
    -- Only while it is running, so the page can treat its presence as the
    -- countdown and nothing else.
    'starts_at', case when pending then rm.starts_at else null end,
    'deadline', case when rm.round_started_at is null then null
                     else rm.round_started_at
                          + make_interval(secs => rm.seconds_per_question) end,
    'i_answered', answered,
    'question', case when qid is null then null
                     else (public.safe_questions(array[qid]) -> 0) end,
    'players', coalesce((
      select jsonb_agg(jsonb_build_object(
               'username', p.username,
               'avatar_url', p.avatar_url,
               'score', rp.score,
               'correct', rp.correct_count,
               'is_me', rp.user_id = me,
               'answered', qid is not null and exists (
                 select 1 from public.room_answers ra
                  where ra.room_id = rm.id and ra.user_id = rp.user_id
                    and ra.question_id = qid)
             ) order by rp.score desc, rp.joined_at)
      from public.room_players rp
      join public.profiles p on p.id = rp.user_id
      where rp.room_id = rm.id), '[]'::jsonb)
  );
end;
$$;

grant execute on function public.room_state(int) to anon, authenticated;

-- ------------------------------------------------------ submit_room_answer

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
  -- client claims to have been.
  if now() > rm.round_started_at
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

  update public.room_players
     set score = score + pts,
         correct_count = correct_count + (case when ok then 1 else 0 end),
         last_seen = now()
   where room_id = rm.id and user_id = auth.uid();

  -- Deliberately says nothing about whether it was right: telling the first
  -- player to answer, while the question is still live for everybody else, is
  -- the leak match-rules.sql is about. room_reveal() opens it for all at once.
  return jsonb_build_object('accepted', true);
end;
$$;

grant execute on function public.submit_room_answer(int, bigint, smallint, int) to authenticated;

-- ------------------------------------------------------------------ check

select
  (select count(*) from information_schema.tables
    where table_schema = 'public' and table_name = 'room_pass')      as room_pass,
  (select count(*) from information_schema.columns
    where table_name = 'rooms' and column_name = 'starts_at')        as starts_at,
  (select count(*) from pg_policies
    where schemaname = 'public' and tablename = 'room_pass')         as room_pass_policies,
  has_function_privilege('authenticated', 'public.join_room(int, text)', 'execute')
                                                                     as join_ok,
  has_function_privilege('anon', 'public.room_pass_hash(text, text)', 'execute')
                                                                     as hash_leaked;
