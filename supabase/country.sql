-- Trivia Round — the country a question is about.
--
-- Run this AFTER schema.sql, seed.sql, match.sql, content.sql and admin.sql.
-- It is safe to run twice.
--
-- Why a column and not a tag: the question bank records a country for roughly
-- two thirds of its rows, across 100-odd countries. As tags that would bury
-- the handful of real tags under a country list, and "Philippine questions
-- only" would be a join rather than a where. Tags stay for things that cut
-- across countries; `country` answers "what is this question about".
--
-- It holds the common English short name as written in the CSV — Philippines,
-- United States, South Korea — or null for a question that belongs to no one
-- country. Nothing validates the spelling, so keep the import tidy.

alter table public.questions add column if not exists country text;

create index if not exists questions_country_idx
  on public.questions (country)
  where country is not null;

-- ------------------------------------------------------------ safe_questions
-- The grading-safe shape sent to the browser. Still no correct_index.

create or replace function public.safe_questions(p_ids bigint[])
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(s.obj order by s.ord), '[]'::jsonb)
  from (
    select
      array_position(p_ids, qq.id) as ord,
      jsonb_build_object(
        'id', qq.id,
        'prompt', qq.prompt,
        'options', to_jsonb(qq.options),
        'difficulty', qq.difficulty,
        'category', c.name,
        'country', qq.country,
        'tags', coalesce(
          (select jsonb_agg(t.name) from public.question_tags qt
            join public.tags t on t.id = qt.tag_id
           where qt.question_id = qq.id),
          '[]'::jsonb)
      ) as obj
    from public.questions qq
    join public.categories c on c.id = qq.category_id
    where qq.id = any(p_ids)
  ) s;
$$;

-- --------------------------------------------------------- admin_save_question
-- Same as in admin.sql, plus `country`, and `answer` as an alternative to
-- `correct_index`: the importer may send the correct option's text instead of
-- its position, which is what the question-bank CSV carries.

create or replace function public.admin_save_question(p jsonb)
returns bigint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  cat_id int;
  opts text[];
  ci int;
  qid bigint;
  tag_slug text;
  ans text;
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;

  select id into cat_id from public.categories
   where slug = lower(trim(p ->> 'category'))
      or lower(name) = lower(trim(p ->> 'category'));
  if cat_id is null then
    raise exception 'Unknown category: %', coalesce(p ->> 'category', '(blank)');
  end if;

  select array_agg(trim(value)) into opts
  from jsonb_array_elements_text(p -> 'options')
  where trim(value) <> '';

  if opts is null or array_length(opts, 1) < 2 or array_length(opts, 1) > 4 then
    raise exception 'A question needs between 2 and 4 options.';
  end if;

  -- Position of the right answer: either given outright, or found by matching
  -- the answer text against the options.
  if (p ->> 'correct_index') is not null and (p ->> 'correct_index') <> '' then
    ci := (p ->> 'correct_index')::int;
  elsif (p ->> 'answer') is not null and trim(p ->> 'answer') <> '' then
    ans := trim(p ->> 'answer');
    ci := array_position(opts, ans) - 1;
    if ci is null or ci < 0 then
      -- second pass, ignoring case, because that is the usual cause
      select min(i) - 1 into ci
        from generate_subscripts(opts, 1) i
       where lower(opts[i]) = lower(ans);
    end if;
    if ci is null or ci < 0 then
      raise exception 'The answer "%" is not one of the options.', ans;
    end if;
  end if;

  if ci is null or ci < 0 or ci >= array_length(opts, 1) then
    raise exception 'correct_index % is outside the options.', coalesce(ci::text, 'null');
  end if;

  if coalesce(trim(p ->> 'prompt'), '') = '' then
    raise exception 'The question text is empty.';
  end if;

  if (p ->> 'id') is not null and (p ->> 'id') <> '' then
    update public.questions
       set category_id = cat_id,
           difficulty  = coalesce(nullif(p ->> 'difficulty', ''), 'medium'),
           prompt      = trim(p ->> 'prompt'),
           options     = opts,
           correct_index = ci,
           explanation = nullif(trim(coalesce(p ->> 'explanation', '')), ''),
           source_url  = nullif(trim(coalesce(p ->> 'source_url', '')), ''),
           country     = nullif(trim(coalesce(p ->> 'country', '')), ''),
           status      = coalesce(nullif(p ->> 'status', ''), 'draft')
     where id = (p ->> 'id')::bigint
    returning id into qid;
  else
    insert into public.questions
      (category_id, difficulty, prompt, options, correct_index, explanation,
       source_url, country, status, created_by)
    values (
      cat_id,
      coalesce(nullif(p ->> 'difficulty', ''), 'medium'),
      trim(p ->> 'prompt'),
      opts,
      ci,
      nullif(trim(coalesce(p ->> 'explanation', '')), ''),
      nullif(trim(coalesce(p ->> 'source_url', '')), ''),
      nullif(trim(coalesce(p ->> 'country', '')), ''),
      coalesce(nullif(p ->> 'status', ''), 'draft'),
      auth.uid()
    )
    returning id into qid;
  end if;

  if p ? 'tags' then
    delete from public.question_tags where question_id = qid;
    for tag_slug in select lower(trim(value)) from jsonb_array_elements_text(p -> 'tags')
    loop
      continue when tag_slug = '';
      insert into public.tags (slug, name)
      values (tag_slug, initcap(replace(tag_slug, '-', ' ')))
      on conflict (slug) do nothing;

      insert into public.question_tags (question_id, tag_id)
      select qid, t.id from public.tags t where t.slug = tag_slug
      on conflict do nothing;
    end loop;
  end if;

  return qid;
end;
$$;

-- ------------------------------------------------------------ admin_questions
-- Returns country as well, so the editor can show and keep it. The return type
-- changes, so the old one has to go first.

drop function if exists public.admin_questions(text, text, int);

create or replace function public.admin_questions(
  p_search text default null, p_status text default null, p_limit int default 50
)
returns table (
  id bigint, prompt text, options text[], correct_index smallint,
  explanation text, category text, category_slug text, difficulty text,
  country text, status text, asked bigint, accuracy numeric
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;

  return query
    select q.id, q.prompt, q.options, q.correct_index, q.explanation,
           c.name, c.slug, q.difficulty, q.country, q.status,
           (select count(*) from public.answers a where a.question_id = q.id),
           (select round((count(*) filter (where a.is_correct))::numeric
                         / nullif(count(*), 0) * 100, 1)
              from public.answers a where a.question_id = q.id)
    from public.questions q
    join public.categories c on c.id = q.category_id
    where (p_status is null or p_status = 'all' or q.status = p_status)
      and (p_search is null or p_search = '' or q.prompt ilike '%' || p_search || '%')
    order by q.id desc
    limit least(greatest(coalesce(p_limit, 50), 1), 500);
end;
$$;

grant execute on function public.admin_questions(text, text, int) to authenticated;

-- ---------------------------------------------------------- country_counts
-- For a "questions about the Philippines" view later, and for the admin stats.

create or replace function public.country_counts()
returns table (country text, live_count bigint)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select q.country, count(*)
  from public.questions q
  where q.status = 'live' and q.country is not null
  group by q.country
  order by count(*) desc, q.country;
$$;

grant execute on function public.country_counts() to anon, authenticated;
