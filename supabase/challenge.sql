-- Trivia Round — Challenge mode.
--
-- Run after modes.sql and profile.sql. Part of the run order.
--
-- One player picks up to five others and sets them the same ten questions
-- against a sixty-second clock. Unlike a match room, nobody has to be online
-- at the same time: each player runs the set when they get to it, and the
-- standings fill in as people finish.
--
-- What makes it a fair contest rather than a quiz you can study for:
--
--   The questions are not served until you start. create_challenge() picks
--   the ten and stores the ids, but start_challenge() is what hands them
--   over, and it starts your clock in the same statement. There is no call
--   that shows you the questions without costing you the time. This is the
--   whole reason the set is not returned by my_challenges().
--
--   Your sixty seconds are yours. challenge_players.started_at is written
--   once, by start_challenge(), and submit_challenge_answer() measures the
--   deadline from it. Starting again does not reset it -- the second call
--   returns the same clock, already running, so closing the tab and
--   reopening it is not a way to buy more time.
--
--   Scores stay hidden until you have played. challenge_standings() shows
--   everyone's score to a player who has finished, and only your own before
--   that. Seeing the target first would not leak answers, but it would tell
--   you whether to bother trying, and the point is that everyone runs the
--   same set blind.
--
-- Sixty seconds for ten questions is six seconds each, so that is the
-- yardstick for the speed bonus: 60 flat for a correct answer plus up to 40
-- more, decaying to nothing across six seconds. The 30-second curve the solo
-- modes use would hand out almost the full bonus every time here.

-- ------------------------------------------------------------------ tables

create table if not exists public.challenges (
  id           bigserial primary key,
  created_by   uuid not null references public.profiles(id) on delete cascade,
  question_ids bigint[] not null,
  seconds      int not null default 60,
  created_at   timestamptz not null default now(),
  -- A challenge nobody plays should not sit in the list for ever.
  expires_at   timestamptz not null default now() + interval '7 days',
  constraint challenges_len_check check (cardinality(question_ids) between 1 and 20),
  constraint challenges_seconds_check check (seconds between 10 and 600)
);

create index if not exists challenges_creator_idx on public.challenges (created_by, created_at desc);

create table if not exists public.challenge_players (
  challenge_id bigint not null references public.challenges(id) on delete cascade,
  user_id      uuid   not null references public.profiles(id) on delete cascade,
  -- invited -> playing -> done. A player who runs out of time without
  -- calling finish is swept to done by challenge_standings().
  status       text not null default 'invited'
                 check (status in ('invited', 'playing', 'done')),
  started_at   timestamptz,
  finished_at  timestamptz,
  score        int not null default 0,
  correct_count  int not null default 0,
  answered_count int not null default 0,
  primary key (challenge_id, user_id)
);

create index if not exists challenge_players_user_idx
  on public.challenge_players (user_id, status);

create table if not exists public.challenge_answers (
  challenge_id bigint not null references public.challenges(id) on delete cascade,
  user_id      uuid   not null references public.profiles(id) on delete cascade,
  question_id  bigint not null references public.questions(id),
  chosen_index smallint,
  is_correct   boolean not null,
  points       int not null default 0,
  ms_taken     int,
  answered_at  timestamptz not null default now(),
  primary key (challenge_id, user_id, question_id)
);

-- No policies anywhere: every reader and writer below is SECURITY DEFINER,
-- which is how the rest of this schema keeps correct_index away from clients.
alter table public.challenges        enable row level security;
alter table public.challenge_players enable row level security;
alter table public.challenge_answers enable row level security;

-- ------------------------------------------------------- finding people

/**
 * Usernames matching a fragment, for the invite box.
 *
 * Usernames and avatars are already public on the rankings boards, so this
 * exposes nothing new. It does not return ids for anyone the caller cannot
 * already see listed, and never returns an email.
 */
create or replace function public.search_players(p_q text, p_limit int default 8)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', t.id,
           'username', t.username,
           'display_name', t.display_name,
           'avatar_url', t.avatar_url
         ) order by t.username), '[]'::jsonb)
  from (
    select p.id, p.username, p.display_name, p.avatar_url
    from public.profiles p
    where auth.uid() is not null
      and p.id <> auth.uid()
      and coalesce(p_q, '') <> ''
      and (p.username ilike '%' || p_q || '%'
           or p.display_name ilike '%' || p_q || '%')
    order by
      -- A name that starts with what was typed comes first.
      (p.username ilike p_q || '%') desc,
      p.username
    limit greatest(1, least(coalesce(p_limit, 8), 20))
  ) t;
$$;

grant execute on function public.search_players(text, int) to authenticated;

-- -------------------------------------------------------------- creating

/**
 * Set up to five people the same ten questions.
 *
 * Opponents are given by username. An unknown name is an error rather than a
 * silent drop: being quietly left out of a challenge somebody thinks they
 * sent you is worse than a typo being refused.
 */
create or replace function public.create_challenge(
  p_usernames  text[],
  p_categories text[] default null,
  p_count      int default 10,
  p_seconds    int default 60
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  me uuid := auth.uid();
  ids bigint[];
  opponent_ids uuid[];
  missing text;
  cid bigint;
  n int := greatest(1, least(coalesce(p_count, 10), 20));
begin
  if me is null then
    raise exception 'Sign in to play.' using errcode = '28000';
  end if;
  if coalesce(cardinality(p_usernames), 0) = 0 then
    raise exception 'Choose someone to challenge.' using errcode = '22023';
  end if;
  if cardinality(p_usernames) > 5 then
    raise exception 'You can challenge at most five people.' using errcode = '22023';
  end if;

  -- Resolve the names first, so a typo fails before anything is written.
  select array_agg(distinct p.id) into opponent_ids
  from public.profiles p
  where p.username = any (p_usernames) and p.id <> me;

  if coalesce(cardinality(opponent_ids), 0) <> (
       select count(distinct u) from unnest(p_usernames) u where u <> (
         select username from public.profiles where id = me))
  then
    select string_agg(u, ', ') into missing
    from unnest(p_usernames) u
    where not exists (select 1 from public.profiles p where p.username = u and p.id <> me);
    raise exception 'No player called %.', coalesce(missing, '?') using errcode = '22023';
  end if;

  -- Ten live questions the challenger has not just been served elsewhere is
  -- not worth enforcing: everyone gets the same set, so a question the
  -- creator happens to know is a question they will also answer fastest, and
  -- the others still face it fresh.
  select array_agg(q.id) into ids
  from (
    select q.id
    from public.questions q
    join public.categories c on c.id = q.category_id
    where q.status = 'live'
      and (p_categories is null
           or cardinality(p_categories) = 0
           or c.slug = any (p_categories))
    order by random()
    limit n
  ) q;

  if coalesce(cardinality(ids), 0) < n then
    raise exception 'Not enough live questions in those categories.' using errcode = '22023';
  end if;

  insert into public.challenges (created_by, question_ids, seconds)
  values (me, ids, greatest(10, least(coalesce(p_seconds, 60), 600)))
  returning id into cid;

  -- The creator is a player like any other and has not played yet either.
  insert into public.challenge_players (challenge_id, user_id, status)
  select cid, u, 'invited'
  from unnest(array[me] || opponent_ids) u;

  return jsonb_build_object(
    'challenge_id', cid,
    'total', cardinality(ids),
    'seconds', (select seconds from public.challenges where id = cid),
    'invited', cardinality(opponent_ids)
  );
end;
$$;

grant execute on function public.create_challenge(text[], text[], int, int) to authenticated;

-- --------------------------------------------------------------- playing

/**
 * Start, or resume, my run. Returns the questions and the deadline.
 *
 * started_at is written once. Calling this again returns the same clock,
 * still running, so reloading the page mid-run picks up where it was and
 * does not hand out a fresh minute.
 */
create or replace function public.start_challenge(p_challenge_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  me uuid := auth.uid();
  c public.challenges;
  cp public.challenge_players;
begin
  if me is null then
    raise exception 'Sign in to play.' using errcode = '28000';
  end if;

  select * into c from public.challenges where id = p_challenge_id;
  if not found then
    raise exception 'No such challenge.' using errcode = '22023';
  end if;
  if now() > c.expires_at then
    raise exception 'This challenge has expired.' using errcode = '22023';
  end if;

  select * into cp from public.challenge_players
   where challenge_id = c.id and user_id = me for update;
  if not found then
    raise exception 'You were not challenged to this one.' using errcode = '42501';
  end if;
  if cp.status = 'done' then
    raise exception 'You have already played this challenge.' using errcode = '22023';
  end if;

  if cp.started_at is null then
    update public.challenge_players
       set status = 'playing', started_at = now()
     where challenge_id = c.id and user_id = me
     returning * into cp;
  end if;

  return jsonb_build_object(
    'challenge_id', c.id,
    'questions', public.safe_questions(c.question_ids),
    'seconds', c.seconds,
    'started_at', cp.started_at,
    'ends_at', cp.started_at + make_interval(secs => c.seconds),
    'server_now', now(),
    -- What I have already answered, so a reload does not offer them again.
    'answered', coalesce((
      select jsonb_agg(ca.question_id)
      from public.challenge_answers ca
      where ca.challenge_id = c.id and ca.user_id = me), '[]'::jsonb)
  );
end;
$$;

grant execute on function public.start_challenge(bigint) to authenticated;

/**
 * Grade one answer against my own sixty seconds.
 *
 * 60 for a correct answer plus up to 40 that fades out over six seconds --
 * the per-question share of the whole clock.
 */
create or replace function public.submit_challenge_answer(
  p_challenge_id bigint,
  p_question_id  bigint,
  p_choice       smallint,
  p_ms           int default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  me uuid := auth.uid();
  c public.challenges;
  cp public.challenge_players;
  q public.questions;
  ok boolean;
  pts int := 0;
  speed numeric;
  per_question_ms numeric;
begin
  if me is null then
    raise exception 'Sign in to play.' using errcode = '28000';
  end if;

  select * into c from public.challenges where id = p_challenge_id;
  if not found then
    raise exception 'No such challenge.' using errcode = '22023';
  end if;

  select * into cp from public.challenge_players
   where challenge_id = c.id and user_id = me;
  if not found then
    raise exception 'You were not challenged to this one.' using errcode = '42501';
  end if;
  if cp.started_at is null then
    raise exception 'Start the challenge first.' using errcode = '22023';
  end if;
  if cp.status = 'done' then
    raise exception 'Time is up.' using errcode = '22023';
  end if;
  if now() >= cp.started_at + make_interval(secs => c.seconds) then
    raise exception 'Time is up.' using errcode = '22023';
  end if;
  if not (p_question_id = any (c.question_ids)) then
    raise exception 'That question is not part of this challenge.' using errcode = '22023';
  end if;
  if exists (select 1 from public.challenge_answers
              where challenge_id = c.id and user_id = me and question_id = p_question_id) then
    raise exception 'Already answered.' using errcode = '23505';
  end if;

  select * into q from public.questions where id = p_question_id;
  ok := p_choice is not null and p_choice = q.correct_index;

  if ok then
    per_question_ms := (c.seconds * 1000.0) / greatest(1, cardinality(c.question_ids));
    speed := greatest(0, least(1, 1 - (coalesce(p_ms, per_question_ms::int)::numeric / per_question_ms)));
    pts := 60 + round(40 * speed);
  end if;

  insert into public.challenge_answers
    (challenge_id, user_id, question_id, chosen_index, is_correct, points, ms_taken)
  values (c.id, me, p_question_id, p_choice, ok, pts, p_ms);

  update public.challenge_players
     set answered_count = answered_count + 1,
         correct_count  = correct_count + (case when ok then 1 else 0 end),
         score          = score + pts
   where challenge_id = c.id and user_id = me;

  return jsonb_build_object(
    'is_correct', ok,
    'correct_index', q.correct_index,
    'points', pts,
    'explanation', q.explanation
  );
end;
$$;

grant execute on function public.submit_challenge_answer(bigint, bigint, smallint, int) to authenticated;

/** Close my run, whether the clock beat me or I answered everything. */
create or replace function public.finish_challenge(p_challenge_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  me uuid := auth.uid();
  cp public.challenge_players;
begin
  if me is null then
    raise exception 'Sign in to play.' using errcode = '28000';
  end if;

  update public.challenge_players
     set status = 'done', finished_at = coalesce(finished_at, now())
   where challenge_id = p_challenge_id and user_id = me
   returning * into cp;

  if not found then
    raise exception 'You were not challenged to this one.' using errcode = '42501';
  end if;

  return public.challenge_standings(p_challenge_id);
end;
$$;

grant execute on function public.finish_challenge(bigint) to authenticated;

-- ------------------------------------------------------------- standings

/**
 * Who scored what.
 *
 * Everyone's scores once I have played; only my own before that. A player
 * whose minute ran out without them pressing anything is swept to done here,
 * so a abandoned run stops blocking the standings for the rest.
 */
create or replace function public.challenge_standings(p_challenge_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  me uuid := auth.uid();
  c public.challenges;
  mine public.challenge_players;
  revealed boolean;
begin
  if me is null then
    raise exception 'Sign in to play.' using errcode = '28000';
  end if;

  select * into c from public.challenges where id = p_challenge_id;
  if not found then
    raise exception 'No such challenge.' using errcode = '22023';
  end if;

  select * into mine from public.challenge_players
   where challenge_id = c.id and user_id = me;
  if not found then
    raise exception 'You were not challenged to this one.' using errcode = '42501';
  end if;

  -- Anyone whose clock has run out is finished, whether or not their browser
  -- ever said so.
  update public.challenge_players cp
     set status = 'done', finished_at = coalesce(cp.finished_at, cp.started_at + make_interval(secs => c.seconds))
   where cp.challenge_id = c.id
     and cp.status = 'playing'
     and cp.started_at is not null
     and now() >= cp.started_at + make_interval(secs => c.seconds);

  select status = 'done' into revealed from public.challenge_players
   where challenge_id = c.id and user_id = me;

  return jsonb_build_object(
    'challenge_id', c.id,
    'total', cardinality(c.question_ids),
    'seconds', c.seconds,
    'created_by', (select username from public.profiles where id = c.created_by),
    'expires_at', c.expires_at,
    'revealed', revealed,
    'my_status', mine.status,
    'players', coalesce((
      select jsonb_agg(jsonb_build_object(
               'username', p.username,
               'avatar_url', p.avatar_url,
               'is_me', cp.user_id = me,
               'status', cp.status,
               -- Held back until I have played. My own row is always mine
               -- to see.
               'score', case when revealed or cp.user_id = me then cp.score else null end,
               'correct', case when revealed or cp.user_id = me then cp.correct_count else null end,
               'answered', case when revealed or cp.user_id = me then cp.answered_count else null end
             ) order by
               -- Finished players first, best score at the top. Anyone still
               -- to play sits underneath, in join order.
               (cp.status = 'done') desc, cp.score desc, cp.finished_at)
      from public.challenge_players cp
      join public.profiles p on p.id = cp.user_id
      where cp.challenge_id = c.id), '[]'::jsonb)
  );
end;
$$;

grant execute on function public.challenge_standings(bigint) to authenticated;

/** Every challenge I am part of, newest first. Never the questions. */
create or replace function public.my_challenges(p_limit int default 30)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'challenge_id', t.id,
           'created_by', t.creator,
           'i_created', t.created_by = auth.uid(),
           'total', cardinality(t.question_ids),
           'seconds', t.seconds,
           'created_at', t.created_at,
           'expires_at', t.expires_at,
           'expired', now() > t.expires_at,
           'my_status', t.my_status,
           'my_score', t.my_score,
           'players', t.players,
           'played', t.played
         ) order by t.created_at desc), '[]'::jsonb)
  from (
    select c.*,
           (select username from public.profiles where id = c.created_by) as creator,
           mine.status as my_status,
           case when mine.status = 'done' then mine.score else null end as my_score,
           (select count(*) from public.challenge_players x where x.challenge_id = c.id) as players,
           (select count(*) from public.challenge_players x
             where x.challenge_id = c.id and x.status = 'done') as played
    from public.challenges c
    join public.challenge_players mine
      on mine.challenge_id = c.id and mine.user_id = auth.uid()
    where auth.uid() is not null
    order by c.created_at desc
    limit greatest(1, least(coalesce(p_limit, 30), 100))
  ) t;
$$;

grant execute on function public.my_challenges(int) to authenticated;

-- ------------------------------------------------------------------ check

select
  (select count(*) from information_schema.tables
    where table_schema = 'public'
      and table_name in ('challenges', 'challenge_players', 'challenge_answers')) as tables_made,
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in ('create_challenge', 'start_challenge', 'submit_challenge_answer',
                        'finish_challenge', 'challenge_standings', 'my_challenges',
                        'search_players')) as functions_made;
