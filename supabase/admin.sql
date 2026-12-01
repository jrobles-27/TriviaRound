-- Trivia Round — admin functions. Run after schema.sql.
--
-- Every function here re-checks is_admin() itself. They are SECURITY DEFINER,
-- so the check is the only thing standing between a signed-in player and the
-- answer key; it is never left to the page.

create or replace function public.admin_stats()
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

  return jsonb_build_object(
    'players',          (select count(*) from public.profiles),
    'players_7d',       (select count(*) from public.profiles where created_at > now() - interval '7 days'),
    'questions_live',   (select count(*) from public.questions where status = 'live'),
    'questions_draft',  (select count(*) from public.questions where status = 'draft'),
    'questions_retired',(select count(*) from public.questions where status = 'retired'),
    'answers_total',    (select count(*) from public.answers),
    'rounds_today',     (select count(*) from public.attempts
                          where mode = 'daily' and play_date = public.today_manila()),
    'rounds_finished_today', (select count(*) from public.attempts
                          where mode = 'daily' and play_date = public.today_manila()
                            and finished_at is not null),
    'reports_open',     (select count(*) from public.reports where status = 'open'),
    'rooms_busy',       (select count(*) from public.rooms where status <> 'open'),
    'accuracy_overall', (select round((count(*) filter (where is_correct))::numeric
                                      / nullif(count(*), 0) * 100, 1) from public.answers),
    'daily_counts',     coalesce((
        select jsonb_agg(jsonb_build_object('play_date', d.play_date, 'players', d.players)
                         order by d.play_date)
        from (
          select play_date, count(*)::int as players
          from public.attempts
          where mode = 'daily' and finished_at is not null
            and play_date > public.today_manila() - 14
          group by play_date
        ) d), '[]'::jsonb),
    'hardest',          coalesce((
        select jsonb_agg(jsonb_build_object('id', h.question_id, 'prompt', h.prompt,
                                            'asked', h.asked, 'accuracy', h.acc) order by h.acc)
        from (
          select a.question_id, q.prompt, count(*)::int as asked,
                 round((count(*) filter (where a.is_correct))::numeric / count(*) * 100, 1) as acc
          from public.answers a
          join public.questions q on q.id = a.question_id
          group by a.question_id, q.prompt
          having count(*) >= 5
          order by acc asc
          limit 8
        ) h), '[]'::jsonb)
  );
end;
$$;

-- ---------------------------------------------------------------- reports

create or replace function public.admin_reports(p_status text default 'open', p_limit int default 100)
returns table (
  id bigint, question_id bigint, prompt text, reason text,
  detail text, status text, reporter text, created_at timestamptz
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
    select r.id, r.question_id, q.prompt, r.reason, r.detail, r.status,
           p.username, r.created_at
    from public.reports r
    left join public.questions q on q.id = r.question_id
    left join public.profiles p on p.id = r.user_id
    where p_status is null or p_status = 'all' or r.status = p_status
    order by r.created_at desc
    limit least(greatest(coalesce(p_limit, 100), 1), 500);
end;
$$;

create or replace function public.admin_set_report_status(p_id bigint, p_status text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;
  update public.reports set status = p_status where id = p_id;
end;
$$;

-- -------------------------------------------------------------- questions

create or replace function public.admin_questions(
  p_search text default null, p_status text default null, p_limit int default 50
)
returns table (
  id bigint, prompt text, options text[], correct_index smallint,
  explanation text, category text, category_slug text, difficulty text,
  status text, asked bigint, accuracy numeric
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
           c.name, c.slug, q.difficulty, q.status,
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

create or replace function public.admin_set_question_status(p_id bigint, p_status text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;
  update public.questions set status = p_status where id = p_id;
end;
$$;

-- Takes one question as JSON. Used by the single-question form and, row by
-- row, by the CSV import below.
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

  ci := (p ->> 'correct_index')::int;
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
           status      = coalesce(nullif(p ->> 'status', ''), 'draft')
     where id = (p ->> 'id')::bigint
    returning id into qid;
  else
    insert into public.questions
      (category_id, difficulty, prompt, options, correct_index, explanation, source_url, status, created_by)
    values (
      cat_id,
      coalesce(nullif(p ->> 'difficulty', ''), 'medium'),
      trim(p ->> 'prompt'),
      opts,
      ci,
      nullif(trim(coalesce(p ->> 'explanation', '')), ''),
      nullif(trim(coalesce(p ->> 'source_url', '')), ''),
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

-- Bulk import. Each row is tried on its own, so one bad line does not lose the
-- rest of the file; the result says exactly which rows failed and why.
create or replace function public.admin_import_questions(p_rows jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  item jsonb;
  i int := 0;
  qid bigint;
  out_rows jsonb := '[]'::jsonb;
  ok_count int := 0;
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;

  for item in select * from jsonb_array_elements(p_rows)
  loop
    i := i + 1;
    begin
      qid := public.admin_save_question(item);
      ok_count := ok_count + 1;
      out_rows := out_rows || jsonb_build_object('row', i, 'ok', true, 'id', qid);
    exception when others then
      out_rows := out_rows || jsonb_build_object('row', i, 'ok', false, 'error', SQLERRM);
    end;
  end loop;

  return jsonb_build_object('imported', ok_count, 'total', i, 'rows', out_rows);
end;
$$;

grant execute on function public.admin_stats()                              to authenticated;
grant execute on function public.admin_reports(text, int)                   to authenticated;
grant execute on function public.admin_set_report_status(bigint, text)      to authenticated;
grant execute on function public.admin_questions(text, text, int)           to authenticated;
grant execute on function public.admin_set_question_status(bigint, text)    to authenticated;
grant execute on function public.admin_save_question(jsonb)                 to authenticated;
grant execute on function public.admin_import_questions(jsonb)              to authenticated;
