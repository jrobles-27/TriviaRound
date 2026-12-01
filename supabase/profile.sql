-- Trivia Round — profiles, site statistics, the four leaderboards, and
-- multi-category Random.
--
-- Run after modes.sql. Safe to run twice. Run revoke-internals.sql after this,
-- because `create or replace` re-grants EXECUTE to PUBLIC every time.

-- ----------------------------------------------------------- profile fields

alter table public.profiles add column if not exists country text;
alter table public.profiles add column if not exists favorite_categories text[] not null default '{}';

-- ------------------------------------------------------------ editing a profile

/**
 * Edit your own profile. Only ever your own: the row is found by auth.uid(),
 * never by an id from the caller.
 *
 * Returns the saved row, so the page shows what the database kept rather than
 * what the form hoped for — usernames get lower-cased and trimmed here, and a
 * caller that redisplayed its own input would quietly disagree with the
 * leaderboard.
 */
create or replace function public.update_my_profile(p jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  me uuid := auth.uid();
  new_username text;
  new_display text;
  new_country text;
  new_favs text[];
  out_row public.profiles;
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = '28000';
  end if;

  if p ? 'username' then
    new_username := lower(trim(p ->> 'username'));
    if new_username !~ '^[a-z0-9][a-z0-9._-]{2,19}$' then
      raise exception 'A username is 3 to 20 characters: letters, numbers, dot, dash or underscore.'
        using errcode = '22023';
    end if;
    if exists (select 1 from public.profiles where username = new_username and id <> me) then
      raise exception 'That username is taken.' using errcode = '23505';
    end if;
  end if;

  if p ? 'display_name' then
    new_display := nullif(trim(p ->> 'display_name'), '');
    if length(new_display) > 40 then
      raise exception 'A display name is at most 40 characters.' using errcode = '22023';
    end if;
  end if;

  if p ? 'country' then
    new_country := nullif(trim(p ->> 'country'), '');
    if length(new_country) > 60 then
      raise exception 'That country name is too long.' using errcode = '22023';
    end if;
  end if;

  if p ? 'favorite_categories' then
    select coalesce(array_agg(c.slug), '{}') into new_favs
    from public.categories c
    where c.slug in (select lower(trim(value)) from jsonb_array_elements_text(p -> 'favorite_categories'));
  end if;

  update public.profiles
     set username            = coalesce(new_username, username),
         display_name        = case when p ? 'display_name' then new_display else display_name end,
         country             = case when p ? 'country' then new_country else country end,
         favorite_categories = coalesce(new_favs, favorite_categories),
         avatar_url          = case when p ? 'avatar_url'
                                    then nullif(trim(p ->> 'avatar_url'), '')
                                    else avatar_url end
   where id = me
  returning * into out_row;

  return to_jsonb(out_row);
end;
$$;

grant execute on function public.update_my_profile(jsonb) to authenticated;

-- ------------------------------------------------------------ my statistics

/**
 * Everything the profile page shows. "Answered" counts every answer; "unique"
 * counts distinct questions, and the two differ once Random has wrapped round
 * the bank and started repeating.
 */
create or replace function public.my_profile_stats()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with mine as (
    select an.*, at.mode
    from public.answers an
    join public.attempts at on at.id = an.attempt_id
    where at.user_id = auth.uid()
  ),
  totals as (
    select
      count(*)                                   as answered,
      count(distinct question_id)                as unique_questions,
      count(*) filter (where is_correct)         as correct,
      coalesce(sum(points), 0)                   as points
    from mine
  ),
  per_mode as (
    select jsonb_object_agg(mode, jsonb_build_object(
             'answered', n, 'correct', ok, 'points', pts
           )) as modes
    from (
      select mode, count(*) as n, count(*) filter (where is_correct) as ok,
             coalesce(sum(points), 0) as pts
      from mine group by mode
    ) m
  ),
  per_cat as (
    select coalesce(jsonb_agg(jsonb_build_object(
             'slug', slug, 'name', name,
             'answered', n, 'correct', ok,
             'accuracy', case when n = 0 then null else round(ok::numeric / n * 100, 1) end,
             'live', live
           ) order by n desc, name), '[]'::jsonb) as cats
    from (
      select c.slug, c.name,
             count(mine.id)                               as n,
             count(mine.id) filter (where mine.is_correct) as ok,
             (select count(*) from public.questions q2
               where q2.category_id = c.id and q2.status = 'live') as live
      from public.categories c
      left join public.questions q on q.category_id = c.id
      left join mine on mine.question_id = q.id
      group by c.id, c.slug, c.name
    ) x
  )
  select jsonb_build_object(
    'answered', (select answered from totals),
    'unique_questions', (select unique_questions from totals),
    'correct', (select correct from totals),
    'points', (select points from totals),
    'accuracy', case when (select answered from totals) = 0 then null
                     else round((select correct from totals)::numeric
                                / (select answered from totals) * 100, 1) end,
    'live_questions', (select count(*) from public.questions where status = 'live'),
    'sprint_best', (select sprint_best from public.profiles where id = auth.uid()),
    'by_mode', coalesce((select modes from per_mode), '{}'::jsonb),
    'by_category', (select cats from per_cat)
  );
$$;

grant execute on function public.my_profile_stats() to authenticated;

-- --------------------------------------------------------------- site stats

/** Public numbers for the statistics page. No personal data in here. */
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
    'countries', (select count(distinct country) from public.questions
                   where country is not null and status = 'live'),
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

-- ------------------------------------------------------------ leaderboards

/** Daily, all time: the sum of every daily round a player has finished. */
create or replace function public.daily_all_time(p_limit int default 25)
returns table (username text, display_name text, avatar_url text,
               score bigint, rounds bigint, correct bigint)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.username, p.display_name, p.avatar_url,
         sum(a.score)::bigint, count(*)::bigint, sum(a.correct_count)::bigint
  from public.attempts a
  join public.profiles p on p.id = a.user_id
  where a.mode = 'daily' and a.finished_at is not null
  group by p.id, p.username, p.display_name, p.avatar_url
  order by 4 desc, 5 desc
  limit least(greatest(coalesce(p_limit, 25), 1), 100);
$$;

/** Random, by points accumulated. Endless mode, so the measure is volume. */
create or replace function public.random_leaderboard(p_limit int default 25)
returns table (username text, display_name text, avatar_url text,
               score bigint, answered bigint, accuracy numeric)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.username, p.display_name, p.avatar_url,
         sum(a.score)::bigint, sum(a.answered_count)::bigint,
         case when sum(a.answered_count) = 0 then null
              else round(sum(a.correct_count)::numeric / sum(a.answered_count) * 100, 1) end
  from public.attempts a
  join public.profiles p on p.id = a.user_id
  where a.mode = 'random'
  group by p.id, p.username, p.display_name, p.avatar_url
  order by 4 desc
  limit least(greatest(coalesce(p_limit, 25), 1), 100);
$$;

/** Sprint, by personal record. */
create or replace function public.sprint_leaderboard(p_limit int default 25)
returns table (username text, display_name text, avatar_url text, best int)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.username, p.display_name, p.avatar_url, p.sprint_best
  from public.profiles p
  where p.sprint_best > 0
  order by p.sprint_best desc, p.username
  limit least(greatest(coalesce(p_limit, 25), 1), 100);
$$;

grant execute on function public.daily_all_time(int) to anon, authenticated;
grant execute on function public.random_leaderboard(int) to anon, authenticated;
grant execute on function public.sprint_leaderboard(int) to anon, authenticated;

-- -------------------------------------------- Random across several categories

-- The single-category versions are replaced outright rather than overloaded:
-- two candidates differing only by text vs text[] is the kind of ambiguity
-- PostgREST resolves at the worst possible moment.
drop function if exists public.pick_question(uuid, bigint[], text);
drop function if exists public.start_random(text);
drop function if exists public.next_question(bigint, text);

create or replace function public.pick_question(
  p_user uuid,
  p_exclude bigint[] default '{}',
  p_categories text[] default null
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
    and (p_categories is null
         or cardinality(p_categories) = 0
         or c.slug = any (p_categories))
  order by seen.last_seen nulls first, random()
  limit 1;
$$;

create or replace function public.start_random(p_categories text[] default null)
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

  qid := public.pick_question(auth.uid(), '{}', p_categories);
  if qid is null then
    raise exception 'No live questions in those categories.' using errcode = '22023';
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
  if a.finished_at is not null then
    raise exception 'This round is already finished.' using errcode = '22023';
  end if;
  if a.ends_at is not null and now() >= a.ends_at then
    return jsonb_build_object('time_up', true);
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
    'questions', public.safe_questions(array[qid]),
    'ends_at', a.ends_at,
    'server_now', now()
  );
end;
$$;

grant execute on function public.start_random(text[]) to authenticated;
grant execute on function public.next_question(bigint, text[]) to authenticated;
revoke all on function public.pick_question(uuid, bigint[], text[]) from public, anon, authenticated;

-- ------------------------------------------------------------------- check

select
  (select count(*) from information_schema.columns
    where table_name = 'profiles' and column_name in ('country', 'favorite_categories')) as new_columns,
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in ('update_my_profile','my_profile_stats','site_stats',
                        'daily_all_time','random_leaderboard','sprint_leaderboard')) as new_functions,
  has_function_privilege('authenticated',
    (select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname='public' and p.proname='pick_question'), 'execute') as pick_question_open;
