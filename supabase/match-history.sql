-- Trivia Round — who won each match, and the new default room settings.
--
-- Run after room-host.sql, which owns the previous advance_room. Safe to run
-- twice.
--
-- Why a new table
-- ---------------
-- A finished room is reset and reused: reset_room() deletes room_players and
-- room_answers outright. match_log already records that a match happened and
-- how many were in it, but who came where was thrown away with the room. So
-- "matches won" could not be counted from anything that exists — it needs its
-- own row, written at the moment the room finishes and before anything
-- recycles it.
--
-- Nothing can be backfilled. Every match played before this file ran is gone,
-- so the count starts at zero for everyone, today.

-- The defaults a room returns to. 20 questions at 10 seconds is what people
-- actually set, so it is what an untouched room now offers.
alter table public.rooms alter column question_count set default 20;
alter table public.rooms alter column seconds_per_question set default 10;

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
         question_count = 20, seconds_per_question = 10, updated_at = now()
   where id = p_room_id;
$$;

revoke all on function public.reset_room(int) from public, anon, authenticated;

-- A column default does not reach rows that already exist, and the twelve
-- rooms are never created — only reset. Rooms nobody has taken are brought to
-- the new settings here; a room with a host is left alone, because somebody
-- may be choosing its settings at this moment.
update public.rooms
   set question_count = 20, seconds_per_question = 10, updated_at = now()
 where status = 'open' and host_id is null;

-- ------------------------------------------------------------ match_places

-- One row per player per finished match. place 1 is the winner; a tie on
-- score shares the place, so two players level at the top have both won —
-- which is what the result screen already tells them.
create table if not exists public.match_places (
  match_id       bigint not null references public.match_log(id) on delete cascade,
  user_id        uuid   not null references public.profiles(id) on delete cascade,
  place          int    not null,
  score          int    not null,
  correct_count  int    not null,
  answered_count int    not null,
  primary key (match_id, user_id)
);

create index if not exists match_places_user_idx on public.match_places (user_id);

-- No policy, on purpose: every reader below is SECURITY DEFINER, so nothing
-- needs direct access and a client has none. Same arrangement as questions.
alter table public.match_places enable row level security;

-- ------------------------------------------------------------- advance_room

-- Unchanged except for the finishing branch, which now keeps the placings.
create or replace function public.advance_room(p_room_id int, p_from_index int)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  due boolean;
  log_id bigint;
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
            coalesce(array_length(rm.question_ids, 1), 0))
    returning id into log_id;

    -- Ranked on score alone, so ties share a place. room_players holds only
    -- those still in the room: somebody who walked out mid-match has already
    -- been removed by reap_room and gets no placing, which is the same answer
    -- the result screen gave the people who stayed.
    insert into public.match_places
      (match_id, user_id, place, score, correct_count, answered_count)
    select log_id, rp.user_id,
           rank() over (order by rp.score desc),
           rp.score, rp.correct_count,
           (select count(*) from public.room_answers ra
             where ra.room_id = rm.id and ra.user_id = rp.user_id
               and ra.chosen_index is not null)
    from public.room_players rp
    where rp.room_id = rm.id;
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

-- -------------------------------------------------------- matches_won board

-- A win counts only in a match of at least four players. Three people is a
-- small enough room that winning says more about who showed up than about
-- the trivia, which is the whole reason for the floor.
create or replace function public.match_min_players()
returns int language sql immutable set search_path = public, pg_temp
as $$ select 4; $$;

create or replace function public.matches_leaderboard(p_limit int default 25)
returns table (username text, display_name text, avatar_url text,
               wins bigint, played bigint, win_rate numeric)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.username, p.display_name, p.avatar_url,
         count(*) filter (where mp.place = 1)::bigint as wins,
         count(*)::bigint                             as played,
         round(count(*) filter (where mp.place = 1)::numeric
               / nullif(count(*), 0) * 100, 1)        as win_rate
  from public.match_places mp
  join public.match_log ml on ml.id = mp.match_id
  join public.profiles p   on p.id = mp.user_id
  where ml.players >= public.match_min_players()
  group by p.id, p.username, p.display_name, p.avatar_url
  having count(*) filter (where mp.place = 1) > 0
  order by wins desc, win_rate desc nulls last, played
  limit least(greatest(coalesce(p_limit, 25), 1), 100);
$$;

grant execute on function public.matches_leaderboard(int) to anon, authenticated;
revoke all on function public.match_min_players() from public, anon, authenticated;

select (select count(*) from public.match_log)    as matches_logged,
       (select count(*) from public.match_places) as placings,
       (select question_count from public.rooms where id = 1)        as room1_questions,
       (select seconds_per_question from public.rooms where id = 1)  as room1_seconds;
