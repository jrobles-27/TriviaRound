-- Trivia Round — Challenge figures on the profile, and the same figures for
-- an admin looking at somebody else.
--
-- Run after challenge.sql and profile-modes.sql. Part of the run order.
--
-- my_profile_stats() was a single function that read auth.uid() throughout.
-- The admin panel needs the same numbers for a chosen player, and the honest
-- way to guarantee "the same numbers" is one body with the user as an
-- argument rather than two queries that drift apart. So:
--
--   profile_stats_for(uuid)   does the work. Internal: it takes a user id,
--                             so anyone able to call it could read anyone's
--                             figures. Revoked from anon and authenticated,
--                             the same care pick_question() needs and for
--                             the same reason.
--   my_profile_stats()        profile_stats_for(auth.uid()).
--   admin_user_stats(uuid)    profile_stats_for(that user), behind is_admin().
--
-- Challenge joins the per-mode block:
--
--   played    challenges I have finished
--   won       of those, the ones where nobody who finished beat my score.
--             A challenge only I have finished is not a win -- there was
--             nobody to beat. Ties count for everyone who tied, the same way
--             match placings use rank().
--   avg_score average across finished challenges
--   accuracy  correct over answered

create or replace function public.profile_stats_for(p_user uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with me as (select p_user as uid),
  att as (
    select a.*, case when a.mode = 'free' then 'random' else a.mode end as m
    from public.attempts a, me
    where a.user_id = me.uid
  ),
  ans as (
    select an.*, att.m
    from public.answers an
    join att on att.id = an.attempt_id
  ),
  totals as (
    select count(*) as answered,
           count(distinct question_id) as unique_questions,
           count(*) filter (where is_correct) as correct,
           coalesce(sum(points), 0) as points
    from ans
  ),
  acc as (
    select m,
           count(*) as answered,
           count(*) filter (where is_correct) as correct,
           coalesce(sum(points), 0) as points,
           round(avg(ms_taken)) as avg_ms
    from ans group by m
  ),
  mine_matches as (
    select mp.place, mp.score, mp.correct_count, mp.answered_count, ml.players
    from public.match_places mp
    join public.match_log ml on ml.id = mp.match_id, me
    where mp.user_id = me.uid
  ),
  -- Challenges I have finished, each carrying the best score among everyone
  -- who finished it and how many that was.
  mine_challenges as (
    select cp.score, cp.correct_count, cp.answered_count,
           (select max(x.score) from public.challenge_players x
             where x.challenge_id = cp.challenge_id and x.status = 'done') as top_score,
           (select count(*) from public.challenge_players x
             where x.challenge_id = cp.challenge_id and x.status = 'done') as finishers
    from public.challenge_players cp, me
    where cp.user_id = me.uid and cp.status = 'done'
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
             count(ans.id)                              as n,
             count(ans.id) filter (where ans.is_correct) as ok,
             (select count(*) from public.questions q2
               where q2.category_id = c.id and q2.status = 'live') as live
      from public.categories c
      left join public.questions q on q.category_id = c.id
      left join ans on ans.question_id = q.id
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
    'sprint_best', (select sprint_best from public.profiles, me where id = me.uid),

    'matches_won', (select count(*) from mine_matches
                     where place = 1 and players >= public.match_min_players()),

    'mode_detail', jsonb_build_object(
      'daily', jsonb_build_object(
        'played',    (select count(*) from att where m = 'daily' and finished_at is not null),
        'avg_score', (select round(avg(score), 1) from att
                       where m = 'daily' and finished_at is not null),
        'answered',  (select answered from acc where m = 'daily'),
        'accuracy',  (select case when answered = 0 then null
                            else round(correct::numeric / answered * 100, 1) end
                      from acc where m = 'daily')
      ),
      'random', jsonb_build_object(
        'played',    (select count(*) from att where m = 'random'),
        'avg_score', (select round(avg(score), 1) from att where m = 'random'),
        'answered',  (select answered from acc where m = 'random'),
        'accuracy',  (select case when answered = 0 then null
                            else round(correct::numeric / answered * 100, 1) end
                      from acc where m = 'random')
      ),
      'sprint', jsonb_build_object(
        'played',        (select count(*) from att where m = 'sprint' and finished_at is not null),
        'avg_questions', (select round(avg(answered_count), 1) from att
                           where m = 'sprint' and finished_at is not null),
        'avg_ms',        (select avg_ms from acc where m = 'sprint'),
        'answered',      (select answered from acc where m = 'sprint'),
        'accuracy',      (select case when answered = 0 then null
                                else round(correct::numeric / answered * 100, 1) end
                          from acc where m = 'sprint')
      ),
      'match', jsonb_build_object(
        'played',        (select count(*) from mine_matches),
        'won',           (select count(*) from mine_matches
                           where place = 1 and players >= public.match_min_players()),
        'counted',       (select count(*) from mine_matches
                           where players >= public.match_min_players()),
        'avg_place',     (select round(avg(place), 1) from mine_matches),
        'avg_opponents', (select round(avg(players - 1), 1) from mine_matches),
        'avg_score',     (select round(avg(score), 1) from mine_matches),
        'accuracy',      (select case when sum(answered_count) = 0 then null
                                else round(sum(correct_count)::numeric
                                           / sum(answered_count) * 100, 1) end
                          from mine_matches)
      ),
      'challenge', jsonb_build_object(
        'played',    (select count(*) from mine_challenges),
        -- Nobody to beat is not a win.
        'won',       (select count(*) from mine_challenges
                       where finishers > 1 and score = top_score),
        'contested', (select count(*) from mine_challenges where finishers > 1),
        'avg_score', (select round(avg(score), 1) from mine_challenges),
        'answered',  (select coalesce(sum(answered_count), 0) from mine_challenges),
        'accuracy',  (select case when coalesce(sum(answered_count), 0) = 0 then null
                            else round(sum(correct_count)::numeric
                                       / sum(answered_count) * 100, 1) end
                      from mine_challenges)
      )
    ),
    'by_category', (select cats from per_cat)
  );
$$;

-- Takes a user id, so it must not be reachable from a browser.
revoke all on function public.profile_stats_for(uuid) from public, anon, authenticated;

create or replace function public.my_profile_stats()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.profile_stats_for(auth.uid());
$$;

grant execute on function public.my_profile_stats() to authenticated;

-- ------------------------------------------------------- the admin's view

/** The same figures, for a player an admin has picked. */
create or replace function public.admin_user_stats(p_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  prof public.profiles;
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;

  select * into prof from public.profiles where id = p_user_id;
  if not found then
    raise exception 'No such player.' using errcode = '22023';
  end if;

  return public.profile_stats_for(p_user_id)
      || jsonb_build_object(
           'user_id', prof.id,
           'username', prof.username,
           'display_name', prof.display_name,
           'avatar_url', prof.avatar_url,
           'country', prof.country,
           'joined_at', prof.created_at
         );
end;
$$;

grant execute on function public.admin_user_stats(uuid) to authenticated;

/**
 * Players matching a fragment, for the admin's search box.
 *
 * Unlike search_players() this does not hide the caller and is not limited to
 * a handful of rows, because an admin is choosing from the whole roster. It
 * is behind is_admin() for that reason.
 */
create or replace function public.admin_search_users(
  p_q     text default null,
  p_limit int default 50
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', t.id,
             'username', t.username,
             'display_name', t.display_name,
             'avatar_url', t.avatar_url,
             'answered', t.answered,
             'joined_at', t.created_at
           ) order by t.answered desc nulls last, t.username)
    from (
      select p.id, p.username, p.display_name, p.avatar_url, p.created_at,
             (select count(*)
                from public.answers an
                join public.attempts at on at.id = an.attempt_id
               where at.user_id = p.id) as answered
      from public.profiles p
      where coalesce(p_q, '') = ''
         or p.username ilike '%' || p_q || '%'
         or p.display_name ilike '%' || p_q || '%'
      order by p.username
      limit greatest(1, least(coalesce(p_limit, 50), 200))
    ) t), '[]'::jsonb);
end;
$$;

grant execute on function public.admin_search_users(text, int) to authenticated;

-- ------------------------------------------------------------------ check

select
  has_function_privilege('authenticated', 'public.profile_stats_for(uuid)', 'execute') as leaky_internal,
  has_function_privilege('authenticated', 'public.my_profile_stats()', 'execute')      as mine_ok,
  has_function_privilege('authenticated', 'public.admin_user_stats(uuid)', 'execute')  as admin_fn_ok;
