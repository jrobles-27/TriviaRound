-- Trivia Round — match rooms. Run after schema.sql.
--
-- Twelve fixed rooms, as discussed: a room always exists, the first player in
-- becomes host and sets the length and the clock, others join while there is
-- space. Up to 10 players, up to 20 questions, up to 30 seconds each.
--
-- There is no server loop. advance_room() is idempotent and may be called by
-- any player in the room; it only moves on when the clock has run out or
-- everyone has answered. That keeps the round authoritative without a worker.

create table if not exists public.rooms (
  id                    int primary key,
  code                  text unique not null,
  status                text not null default 'open'
                          check (status in ('open', 'playing', 'finished')),
  host_id               uuid references public.profiles(id) on delete set null,
  question_count        int not null default 10 check (question_count between 5 and 20),
  seconds_per_question  int not null default 20 check (seconds_per_question between 5 and 30),
  question_ids          bigint[] not null default '{}',
  current_index         int not null default 0,
  round_started_at      timestamptz,
  finished_at           timestamptz,
  updated_at            timestamptz not null default now()
);

create table if not exists public.room_players (
  room_id        int not null references public.rooms(id) on delete cascade,
  user_id        uuid not null references public.profiles(id) on delete cascade,
  score          int not null default 0,
  correct_count  int not null default 0,
  joined_at      timestamptz not null default now(),
  last_seen      timestamptz not null default now(),
  primary key (room_id, user_id)
);

create table if not exists public.room_answers (
  room_id      int not null references public.rooms(id) on delete cascade,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  question_id  bigint not null references public.questions(id),
  chosen_index smallint,
  is_correct   boolean not null,
  points       int not null default 0,
  ms_taken     int,
  answered_at  timestamptz not null default now(),
  primary key (room_id, user_id, question_id)
);

-- The twelve rooms exist permanently; they are reset, never created.
insert into public.rooms (id, code)
select g, 'R' || lpad(g::text, 2, '0') from generate_series(1, 12) g
on conflict (id) do nothing;

-- ------------------------------------------------------------- internals

create or replace function public.reset_room(p_room_id int)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  delete from public.room_answers where room_id = p_room_id;
  delete from public.room_players where room_id = p_room_id;
  update public.rooms
     set status = 'open', host_id = null, question_ids = '{}',
         current_index = 0, round_started_at = null, finished_at = null,
         question_count = 10, seconds_per_question = 20, updated_at = now()
   where id = p_room_id;
$$;

-- A room whose players have all gone, or which finished more than 10 minutes
-- ago, frees itself up rather than sitting occupied forever.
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
    left join public.room_players rp on rp.room_id = rm.id and rp.last_seen > now() - interval '90 seconds'
    where rm.status <> 'open'
    group by rm.id, rm.finished_at
    having count(rp.user_id) = 0
        or (max(rm.finished_at) is not null and max(rm.finished_at) < now() - interval '10 minutes')
  loop
    perform public.reset_room(r.id);
  end loop;
end;
$$;

-- --------------------------------------------------------------- lobby

create or replace function public.list_rooms()
returns table (
  id int, code text, status text, players int, capacity int,
  question_count int, seconds_per_question int, host text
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
           (select p.username from public.profiles p where p.id = rm.host_id)
    from public.rooms rm
    order by rm.id;
end;
$$;

create or replace function public.join_room(p_room_id int)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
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

  if exists (select 1 from public.room_players where room_id = rm.id and user_id = auth.uid()) then
    update public.room_players set last_seen = now()
     where room_id = rm.id and user_id = auth.uid();
    return jsonb_build_object('room_id', rm.id, 'is_host', rm.host_id = auth.uid(), 'rejoined', true);
  end if;

  if rm.status <> 'open' then
    raise exception 'That round has already started.' using errcode = '22023';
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

  return jsonb_build_object('room_id', rm.id, 'is_host', coalesce(rm.host_id, auth.uid()) = auth.uid(), 'rejoined', false);
end;
$$;

create or replace function public.leave_room(p_room_id int)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare remaining int;
begin
  delete from public.room_players where room_id = p_room_id and user_id = auth.uid();
  select count(*) into remaining from public.room_players where room_id = p_room_id;

  if remaining = 0 then
    perform public.reset_room(p_room_id);
  else
    -- Hand the room to whoever has been there longest.
    update public.rooms
       set host_id = (select user_id from public.room_players
                       where room_id = p_room_id order by joined_at limit 1),
           updated_at = now()
     where id = p_room_id and host_id = auth.uid();
  end if;
end;
$$;

create or replace function public.configure_room(p_room_id int, p_questions int, p_seconds int)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.rooms
     set question_count = least(greatest(p_questions, 5), 20),
         seconds_per_question = least(greatest(p_seconds, 5), 30),
         updated_at = now()
   where id = p_room_id and host_id = auth.uid() and status = 'open';

  if not found then
    raise exception 'Only the host can set this up, and only before the round starts.'
      using errcode = '42501';
  end if;
end;
$$;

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
    select id from public.questions where status = 'live'
    order by random() limit rm.question_count
  ) s;

  if ids is null or array_length(ids, 1) < 1 then
    raise exception 'There are no live questions to play.' using errcode = '22023';
  end if;

  update public.rooms
     set status = 'playing', question_ids = ids, current_index = 0,
         round_started_at = now(), updated_at = now()
   where id = rm.id;
end;
$$;

-- ---------------------------------------------------------------- play

-- Volatile, not stable: alongside the reads this stamps the caller's
-- last_seen, which is what sweep_rooms() uses to tell an abandoned room from
-- a quiet one. A STABLE function may not write, and declaring it so failed
-- every join with "UPDATE is not allowed in a non-volatile function".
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
begin
  select * into rm from public.rooms where id = p_room_id;
  if not found then
    raise exception 'No such room.' using errcode = '22023';
  end if;

  if rm.status = 'playing' and array_length(rm.question_ids, 1) > rm.current_index then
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
    'in_room', exists (select 1 from public.room_players where room_id = rm.id and user_id = me),
    'question_count', rm.question_count,
    'seconds_per_question', rm.seconds_per_question,
    'total', coalesce(array_length(rm.question_ids, 1), rm.question_count),
    'index', rm.current_index,
    'deadline', case when rm.round_started_at is null then null
                     else rm.round_started_at + make_interval(secs => rm.seconds_per_question) end,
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
                  where ra.room_id = rm.id and ra.user_id = rp.user_id and ra.question_id = qid)
             ) order by rp.score desc, rp.joined_at)
      from public.room_players rp
      join public.profiles p on p.id = rp.user_id
      where rp.room_id = rm.id), '[]'::jsonb)
  );
end;
$$;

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
  limit_ms int;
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

  limit_ms := rm.seconds_per_question * 1000;

  -- The clock is the server's. A late answer scores nothing however fast the
  -- client claims to have been.
  if now() > rm.round_started_at + make_interval(secs => rm.seconds_per_question) + interval '1 second' then
    p_choice := null;
  end if;

  select * into q from public.questions where id = p_question_id;
  ok := p_choice is not null and p_choice = q.correct_index;

  if ok then
    pts := 60 + round(40 * greatest(0, least(1, 1 - (coalesce(p_ms, limit_ms)::numeric / limit_ms))));
  end if;

  insert into public.room_answers (room_id, user_id, question_id, chosen_index, is_correct, points, ms_taken)
  values (rm.id, auth.uid(), p_question_id, p_choice, ok, pts, p_ms);

  update public.room_players
     set score = score + pts,
         correct_count = correct_count + (case when ok then 1 else 0 end),
         last_seen = now()
   where room_id = rm.id and user_id = auth.uid();

  return jsonb_build_object(
    'is_correct', ok, 'correct_index', q.correct_index,
    'explanation', q.explanation, 'points', pts
  );
end;
$$;

-- Safe for every client to call on a timer: it advances only when the clock
-- has run out or everyone has answered, and only from the index it was given.
create or replace function public.advance_room(p_room_id int, p_from_index int)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  qid bigint;
  players int;
  answers int;
  expired boolean;
begin
  select * into rm from public.rooms where id = p_room_id for update;
  if not found or rm.status <> 'playing' or rm.current_index <> p_from_index then
    return false;
  end if;

  qid := rm.question_ids[rm.current_index + 1];
  select count(*) into players from public.room_players where room_id = rm.id;
  select count(*) into answers from public.room_answers
   where room_id = rm.id and question_id = qid;

  expired := now() > rm.round_started_at + make_interval(secs => rm.seconds_per_question) + interval '2 seconds';

  if not expired and answers < players then
    return false;
  end if;

  if rm.current_index + 1 >= coalesce(array_length(rm.question_ids, 1), 0) then
    update public.rooms
       set status = 'finished', finished_at = now(), round_started_at = null, updated_at = now()
     where id = rm.id;
  else
    update public.rooms
       set current_index = rm.current_index + 1, round_started_at = now(), updated_at = now()
     where id = rm.id;
  end if;

  return true;
end;
$$;

-- ----------------------------------------------------------------- rls

alter table public.rooms        enable row level security;
alter table public.room_players enable row level security;
alter table public.room_answers enable row level security;

drop policy if exists rooms_read on public.rooms;
create policy rooms_read on public.rooms for select using (true);

drop policy if exists room_players_read on public.room_players;
create policy room_players_read on public.room_players for select using (true);

-- room_answers is never read directly; it would leak who picked what.
drop policy if exists room_answers_own on public.room_answers;
create policy room_answers_own on public.room_answers for select using (user_id = auth.uid());

-- Live updates for the lobby and the scoreboard.
do $$
begin
  begin
    alter publication supabase_realtime add table public.rooms;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.room_players;
  exception when duplicate_object then null;
  end;
end $$;

-- --------------------------------------------------------------- grants

revoke all on function public.reset_room(int) from anon, authenticated;

grant execute on function public.list_rooms()                                        to anon, authenticated;
grant execute on function public.room_state(int)                                     to anon, authenticated;
grant execute on function public.sweep_rooms()                                       to authenticated;
grant execute on function public.join_room(int)                                      to authenticated;
grant execute on function public.leave_room(int)                                     to authenticated;
grant execute on function public.configure_room(int, int, int)                       to authenticated;
grant execute on function public.start_room(int)                                     to authenticated;
grant execute on function public.submit_room_answer(int, bigint, smallint, int)      to authenticated;
grant execute on function public.advance_room(int, int)                              to authenticated;
