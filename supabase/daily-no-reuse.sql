-- Trivia Round — a question appears in the daily round at most once, ever.
--
-- Run after the other files. Safe to run twice.
--
-- Why this exists. The archive and the category pages publish past daily
-- questions *with their answers*, because a client-rendered site gives Google
-- nothing to index and that archive is the whole SEO strategy. The original
-- build_daily_set() drew at random from every live question, which meant a
-- question published in year one could come back as a daily question in year
-- two — with its answer sitting in a search result. Publishing answers and
-- reusing questions cannot both be true.
--
-- So the daily pool is now "live questions that have never been in a daily
-- set". Other modes are unaffected: free play, random and sprint reuse the
-- whole bank, which is fine, because none of them is scored against other
-- players on the same questions.
--
-- Budget: 10 a day is 3,650 a year against 4,850 live, so about sixteen
-- months before the pool runs dry. daily_pool_remaining() below says where it
-- stands; top the bank up before it reaches zero.

create or replace function public.build_daily_set(p_date date default null)
returns public.daily_sets
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  d date := coalesce(p_date, public.today_manila());
  row_out public.daily_sets;
  spent bigint[];
  picked bigint[];
begin
  select * into row_out from public.daily_sets where play_date = d;
  if found then return row_out; end if;

  -- Everything any daily round has ever used.
  select coalesce(array_agg(q), '{}') into spent
  from (select distinct unnest(question_ids) as q from public.daily_sets) s;

  select array_agg(id order by ord) into picked
  from (
    select id, md5(id::text || d::text) as ord
    from public.questions
    where status = 'live'
      and not (id = any (spent))
    order by md5(id::text || d::text)
    limit 10
  ) fresh;

  -- The pool has run dry. Rather than serve a short round, fall back to the
  -- whole bank for the shortfall and let the repeat happen — a repeated
  -- question is worse than nothing, but no round at all is worse still.
  if picked is null or array_length(picked, 1) < 10 then
    raise warning 'Daily pool exhausted: only % unused questions left. Add more.',
      coalesce(array_length(picked, 1), 0);

    select array_agg(id order by ord) into picked
    from (
      select id, md5(id::text || d::text) as ord
      from public.questions
      where status = 'live'
      order by md5(id::text || d::text)
      limit 10
    ) anything;
  end if;

  insert into public.daily_sets (play_date, question_ids)
  values (d, picked)
  returning * into row_out;

  return row_out;
end;
$$;

revoke all on function public.build_daily_set(date) from anon, authenticated;

-- How much runway is left before the daily pool runs out.
create or replace function public.daily_pool_remaining()
returns table (unused bigint, live bigint, days_left int)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with spent as (
    select distinct unnest(question_ids) as id from public.daily_sets
  ),
  pool as (
    select count(*) filter (where q.id not in (select id from spent)) as unused,
           count(*) as live
    from public.questions q
    where q.status = 'live'
  )
  select unused, live, (unused / 10)::int from pool;
$$;

grant execute on function public.daily_pool_remaining() to authenticated;

select * from public.daily_pool_remaining();
