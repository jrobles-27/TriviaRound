-- Trivia Round — find a question by its id from the admin search box.
--
-- Run after admin-paging.sql, which owns the previous version. Safe to run
-- twice. Same signature, so `create or replace` is enough: no drop, and
-- PostgREST keeps seeing exactly one admin_questions.
--
-- Why: the Add form answers a save with "Saved as question 6102", and that
-- number was the one thing the list could not look up. Correcting a question's
-- wording also takes it out of the search that found it, so after an edit
-- there was no way back to the row — the id is the only handle that an edit
-- cannot change. A search that is nothing but digits (a leading # allowed,
-- since the list writes ids that way) now matches the id as well as the text.

create or replace function public.admin_questions(
  p_search text default null,
  p_status text default null,
  p_limit int default 50,
  p_offset int default 0,
  p_category text default null,
  p_sort text default 'id',
  p_desc boolean default true
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  sort_col text;
  dir text;
  total bigint;
  page jsonb;
  search_id bigint;
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;

  -- The sort column is interpolated into the statement, so it is matched
  -- against a list rather than escaped. Anything unrecognised sorts by id,
  -- which is why this is a case and not a quote_ident.
  sort_col := case lower(coalesce(p_sort, ''))
                when 'prompt'     then 'prompt'
                when 'category'   then 'category'
                when 'difficulty' then 'difficulty'
                when 'country'    then 'country'
                when 'status'     then 'status'
                when 'asked'      then 'asked'
                when 'accuracy'   then 'accuracy'
                else 'id'
              end;
  dir := case when p_desc then 'desc' else 'asc' end;

  p_limit  := least(greatest(coalesce(p_limit, 50), 1), 200);
  p_offset := greatest(coalesce(p_offset, 0), 0);

  -- Digits only, so searching "capital" still searches the text and nothing
  -- else. Anything too big for a bigint is left as text: it cannot be an id.
  if coalesce(p_search, '') ~ '^\s*#?\d{1,18}\s*$' then
    search_id := (regexp_replace(p_search, '\D', '', 'g'))::bigint;
  end if;

  -- How many match, for the pager. Counted without the answer statistics,
  -- which no filter looks at.
  select count(*) into total
  from public.questions q
  join public.categories c on c.id = q.category_id
  where (p_status is null or p_status = 'all' or q.status = p_status)
    and (p_category is null or p_category = 'all' or c.slug = p_category)
    and (p_search is null or p_search = ''
         or q.prompt ilike '%' || p_search || '%'
         or q.id = search_id);

  execute format($q$
    select coalesce(jsonb_agg(to_jsonb(r) order by r.%1$I %2$s nulls last, r.id desc),
                    '[]'::jsonb)
    from (
      select q.id, q.prompt, q.options, q.correct_index, q.explanation,
             c.name as category, c.slug as category_slug, q.difficulty,
             q.country, q.status, q.source_url,
             coalesce(t.tags, array[]::text[]) as tags,
             coalesce(s.asked, 0) as asked, s.accuracy
      from public.questions q
      join public.categories c on c.id = q.category_id
      left join (
        select a.question_id,
               count(*) as asked,
               round((count(*) filter (where a.is_correct))::numeric
                     / count(*) * 100, 1) as accuracy
        from public.answers a
        group by a.question_id
      ) s on s.question_id = q.id
      left join (
        select qt.question_id, array_agg(tg.slug order by tg.slug) as tags
        from public.question_tags qt
        join public.tags tg on tg.id = qt.tag_id
        group by qt.question_id
      ) t on t.question_id = q.id
      where ($3::text is null or $3::text = 'all' or q.status = $3::text)
        and ($4::text is null or $4::text = 'all' or c.slug = $4::text)
        and ($5::text is null or $5::text = ''
             or q.prompt ilike '%%' || $5::text || '%%'
             or q.id = $6::bigint)
      order by %1$I %2$s nulls last, q.id desc
      limit $1::int offset $2::int
    ) r
  $q$, sort_col, dir)
  into page
  using p_limit, p_offset, p_status, p_category, p_search, search_id;

  return jsonb_build_object('total', total, 'rows', page);
end;
$$;

grant execute on function public.admin_questions(text, text, int, int, text, text, boolean)
  to authenticated;

-- Not called here to check it: is_admin() reads auth.uid(), and this
-- connection has no JWT, so calling it would only prove it says no.
-- What matters is that exactly one signature survives, or PostgREST cannot
-- tell which one a call means.
select pg_get_function_identity_arguments(p.oid) as args,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated_ok
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname = 'admin_questions';
