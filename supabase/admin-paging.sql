-- Trivia Round — the admin question list, paged, filtered and sorted.
--
-- Run after country.sql, which owns the previous version. Safe to run twice.
--
-- The list was a flat `order by id desc limit 200` over five thousand
-- questions: no way to reach the other 4,800, no way to look at one
-- category, no way to ask which questions people get wrong. It now takes an
-- offset, a category and a sort column, and returns the total alongside the
-- page so the pager knows how many pages there are without a second call.
--
-- The answer counts were two correlated subqueries per row, which is fine
-- for a page and wrong for a sort: ordering by accuracy has to compute it
-- for every matching row before taking fifty of them. They are one grouped
-- join now, so the whole answers table is read once either way.

drop function if exists public.admin_questions(text, text, int);
drop function if exists public.admin_questions(text, text, int, int, text, text, boolean);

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

  -- How many match, for the pager. Counted without the answer statistics,
  -- which no filter looks at.
  select count(*) into total
  from public.questions q
  join public.categories c on c.id = q.category_id
  where (p_status is null or p_status = 'all' or q.status = p_status)
    and (p_category is null or p_category = 'all' or c.slug = p_category)
    and (p_search is null or p_search = '' or q.prompt ilike '%' || p_search || '%');

  execute format($q$
    select coalesce(jsonb_agg(to_jsonb(r) order by r.%1$I %2$s nulls last, r.id desc),
                    '[]'::jsonb)
    from (
      select q.id, q.prompt, q.options, q.correct_index, q.explanation,
             c.name as category, c.slug as category_slug, q.difficulty,
             q.country, q.status,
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
      where ($3::text is null or $3::text = 'all' or q.status = $3::text)
        and ($4::text is null or $4::text = 'all' or c.slug = $4::text)
        and ($5::text is null or $5::text = ''
             or q.prompt ilike '%%' || $5::text || '%%')
      order by %1$I %2$s nulls last, q.id desc
      limit $1::int offset $2::int
    ) r
  $q$, sort_col, dir)
  into page
  using p_limit, p_offset, p_status, p_category, p_search;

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
