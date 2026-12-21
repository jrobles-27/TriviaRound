-- Trivia Round — per-mode figures on the profile, and matches won.
--
-- Run after match-history.sql, which creates match_places. Safe to run twice.
--
-- Replaces my_profile_stats(). The old `by_mode` was one line per mode —
-- answered, correct, points — which is the same three numbers whatever the
-- mode, and says nothing about what each mode is. Each one is measured on its
-- own terms now:
--
--   daily   days played, average score, accuracy
--   random  rounds played, average score a round, accuracy
--   sprint  rounds played, average questions a round, accuracy, average time
--   match   matches played, average placing, average opponents, score, accuracy
--
-- 'free' is folded into random. They are the same activity: start_free_play()
-- was the first version of endless play and start_random() replaced it, so the
-- eleven old attempts belong under the name the mode has now. Nothing calls
-- start_free_play() any more.
--
-- "Rounds played" counts finished rounds for daily and sprint, because both
-- end on their own and an abandoned one is not a round. Random never ends, so
-- there every attempt counts.

create or replace function public.my_profile_stats()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with me as (select auth.uid() as uid),
  -- Every attempt of mine, with 'free' renamed to the mode it became.
  att as (
    select a.*, case when a.mode = 'free' then 'random' else a.mode end as m
    from public.attempts a, me
    where a.user_id = me.uid
  ),
  -- Every answer of mine, carrying the mode it was given in.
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
  -- Accuracy and volume per mode, from the answers.
  acc as (
    select m,
           count(*) as answered,
           count(*) filter (where is_correct) as correct,
           coalesce(sum(points), 0) as points,
           round(avg(ms_taken)) as avg_ms
    from ans group by m
  ),
  -- My matches. match_places exists only from the day it was added, so this
  -- is empty for anything played before then.
  mine_matches as (
    select mp.place, mp.score, mp.correct_count, mp.answered_count, ml.players
    from public.match_places mp
    join public.match_log ml on ml.id = mp.match_id, me
    where mp.user_id = me.uid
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

    -- Wins only count in a match of at least four, which is why this is not
    -- simply the count of first places.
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
      )
    ),
    'by_category', (select cats from per_cat)
  );
$$;

grant execute on function public.my_profile_stats() to authenticated;

select pg_get_function_identity_arguments(p.oid) as args,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated_ok
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname = 'my_profile_stats';
