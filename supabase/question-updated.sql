-- Trivia Round — when a question was last edited.
--
-- Run after admin-find.sql, which owns the previous admin_questions. Safe to
-- run twice.
--
-- Why: questions recorded only created_at, so after correcting a question
-- there was no way to ask which ones had been touched. Working out that two
-- rows had been edited meant reading their physical position in the heap,
-- which is a trick, not an answer: it cannot survive a VACUUM FULL and it
-- cannot tell the panel's edits apart from a one-off UPDATE script.
--
-- Existing rows are backfilled from created_at, not from now(): the column
-- cannot say when something was edited before it existed, and claiming every
-- question was edited the day this ran would be worse than admitting it.
-- So "edited" means "created, or edited since this file was run".

alter table public.questions add column if not exists updated_at timestamptz;

update public.questions set updated_at = created_at where updated_at is null;

alter table public.questions alter column updated_at set default now();
alter table public.questions alter column updated_at set not null;

-- Sorting the list by this column reads every row, which is the one query
-- that has to stay cheap as the bank grows.
create index if not exists questions_updated_idx on public.questions (updated_at desc);

-- A trigger rather than a column set by each function: admin_save_question,
-- admin_set_question_status, a one-off script and an admin writing through
-- the REST API are four write paths, and the table should not depend on all
-- four remembering.
create or replace function public.touch_questions_updated_at()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists questions_touch_updated_at on public.questions;
create trigger questions_touch_updated_at
  before update on public.questions
  for each row execute function public.touch_questions_updated_at();

-- ------------------------------------------------- admin_questions, again
-- Same signature, so `create or replace` is enough: no drop, and PostgREST
-- keeps seeing exactly one admin_questions. Adds updated_at to each row and
-- 'updated' to the sort whitelist.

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
                when 'updated'    then 'updated_at'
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
             q.created_at, q.updated_at,
             q.updated_at > q.created_at as edited,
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

-- Nobody calls the trigger function by name. Revoked from the three roles as
-- well as PUBLIC, because Supabase's default privileges grant EXECUTE on a
-- new public function to each of them explicitly, and revoking from PUBLIC
-- alone leaves those grants in place. A trigger function does not need the
-- writing role to hold EXECUTE — that is checked when the trigger is created,
-- not each time it fires — which the check below proves rather than assumes.
revoke all on function public.touch_questions_updated_at()
  from public, anon, authenticated;

select has_function_privilege('authenticated', 'public.touch_questions_updated_at()', 'execute')
         as authenticated_can_call,
       (select count(*) from public.questions where updated_at is null) as unstamped,
       (select count(*) from public.questions where updated_at > created_at) as edited_rows;
