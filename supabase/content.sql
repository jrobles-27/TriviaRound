-- Trivia Round — public read functions for the archive, category and
-- rankings pages. Run after schema.sql.
--
-- The rule that keeps the game honest while still giving Google something to
-- index: a question becomes public ONLY after it has appeared in a daily round
-- on a date earlier than today. Today's round, and anything never used, stays
-- behind submit_answer(). Everything below enforces that through
-- published_question_ids().

create or replace function public.published_question_ids()
returns bigint[]
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(array_agg(distinct qid), '{}')
  from public.daily_sets ds,
       lateral unnest(ds.question_ids) as qid
  where ds.play_date < public.today_manila();
$$;

-- Full question, answer included. Only ever called with published ids.
create or replace function public.public_questions(p_ids bigint[])
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(j order by j ->> 'prompt'), '[]'::jsonb)
  from (
    select jsonb_build_object(
             'id', q.id,
             'prompt', q.prompt,
             'options', to_jsonb(q.options),
             'correct_index', q.correct_index,
             'explanation', q.explanation,
             'source_url', q.source_url,
             'difficulty', q.difficulty,
             'category', c.name,
             'category_slug', c.slug,
             'tags', coalesce((select jsonb_agg(t.name) from public.question_tags qt
                                join public.tags t on t.id = qt.tag_id
                               where qt.question_id = q.id), '[]'::jsonb)
           ) as j
    from public.questions q
    join public.categories c on c.id = q.category_id
    where q.id = any (p_ids)
      and q.id = any (public.published_question_ids())
      and q.status <> 'retired'
  ) s;
$$;

-- --------------------------------------------------------------- archive

create or replace function public.archive_dates(p_limit int default 60)
returns table (play_date date, questions int, players int)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select ds.play_date,
         coalesce(array_length(ds.question_ids, 1), 0),
         (select count(*)::int from public.attempts a
           where a.mode = 'daily' and a.play_date = ds.play_date and a.finished_at is not null)
  from public.daily_sets ds
  where ds.play_date < public.today_manila()
  order by ds.play_date desc
  limit least(greatest(coalesce(p_limit, 60), 1), 400);
$$;

create or replace function public.archive_round(p_date date)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare ds public.daily_sets;
begin
  if p_date >= public.today_manila() then
    raise exception 'That round has not finished yet.' using errcode = '22023';
  end if;

  select * into ds from public.daily_sets where play_date = p_date;
  if not found then
    return jsonb_build_object('play_date', p_date, 'questions', '[]'::jsonb, 'leaders', '[]'::jsonb);
  end if;

  return jsonb_build_object(
    'play_date', p_date,
    'questions', public.public_questions(ds.question_ids),
    'leaders', coalesce((
      select jsonb_agg(jsonb_build_object('username', p.username, 'score', a.score)
                       order by a.score desc, a.finished_at)
      from (select * from public.attempts
             where mode = 'daily' and play_date = p_date and finished_at is not null
             order by score desc, finished_at limit 10) a
      join public.profiles p on p.id = a.user_id), '[]'::jsonb)
  );
end;
$$;

-- ------------------------------------------------------------ categories

create or replace function public.category_page(p_slug text, p_limit int default 40)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  c public.categories;
  ids bigint[];
begin
  select * into c from public.categories where slug = p_slug;
  if not found then
    raise exception 'No such category.' using errcode = '22023';
  end if;

  select array_agg(q.id) into ids from (
    select id from public.questions
    where category_id = c.id
      and status = 'live'
      and id = any (public.published_question_ids())
    order by id desc
    limit least(greatest(coalesce(p_limit, 40), 1), 200)
  ) q;

  return jsonb_build_object(
    'slug', c.slug,
    'name', c.name,
    'live_count', (select count(*) from public.questions
                    where category_id = c.id and status = 'live'),
    'questions', public.public_questions(coalesce(ids, '{}'))
  );
end;
$$;

-- -------------------------------------------------------------- rankings

create or replace function public.all_time_leaderboard(p_limit int default 25)
returns table (username text, avatar_url text, total_score bigint, rounds bigint, accuracy numeric)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.username,
         p.avatar_url,
         sum(a.score)::bigint,
         count(*)::bigint,
         round(
           (sum(a.correct_count)::numeric / nullif(sum(a.answered_count), 0)) * 100,
           1
         )
  from public.attempts a
  join public.profiles p on p.id = a.user_id
  where a.mode = 'daily' and a.finished_at is not null
  group by p.username, p.avatar_url
  order by sum(a.score) desc
  limit least(greatest(coalesce(p_limit, 25), 1), 100);
$$;

-- A player's own position, so the rankings page can show "you" even when the
-- player is nowhere near the top.
create or replace function public.my_rank()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    (select jsonb_build_object('rank', r.rnk, 'total_score', r.total, 'rounds', r.rounds)
     from (
       select a.user_id,
              sum(a.score) as total,
              count(*) as rounds,
              rank() over (order by sum(a.score) desc) as rnk
       from public.attempts a
       where a.mode = 'daily' and a.finished_at is not null
       group by a.user_id
     ) r
     where r.user_id = auth.uid()),
    jsonb_build_object('rank', null, 'total_score', 0, 'rounds', 0)
  );
$$;

grant execute on function public.published_question_ids()        to anon, authenticated;
grant execute on function public.public_questions(bigint[])      to anon, authenticated;
grant execute on function public.archive_dates(int)              to anon, authenticated;
grant execute on function public.archive_round(date)             to anon, authenticated;
grant execute on function public.category_page(text, int)        to anon, authenticated;
grant execute on function public.all_time_leaderboard(int)       to anon, authenticated;
grant execute on function public.my_rank()                       to authenticated;
