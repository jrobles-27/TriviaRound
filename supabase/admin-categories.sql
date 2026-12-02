-- Trivia Round — categories from the admin panel.
--
-- Run after admin-paging.sql. Safe to run twice.
--
-- Until now the fifteen categories came from seed.sql and the only way to add
-- a sixteenth was to write SQL. Everything that lists categories already
-- reads them from the table — the Random picker, the match host's chips, both
-- admin dropdowns, the generated category pages — so a row is all it takes
-- for a new one to appear everywhere and for questions to be filed under it.
--
-- A category shows up for players once it holds a live question. An empty one
-- in the Random picker is a dead end: start_random() would find nothing and
-- raise, which is a worse answer than not offering it. The admin panel lists
-- every category regardless, because that is where an empty one gets filled.

-- --------------------------------------------------------------- the slug

/**
 * The address half of a category: lower case, words joined by hyphens,
 * everything else dropped. Null if nothing survives. Internal.
 */
create or replace function public.category_slug(p_text text)
returns text
language sql
immutable
set search_path = public, pg_temp
as $$
  select nullif(
    trim(both '-' from
      regexp_replace(lower(btrim(coalesce(p_text, ''))), '[^a-z0-9]+', '-', 'g')),
    '');
$$;

revoke all on function public.category_slug(text) from public, anon, authenticated;

-- ---------------------------------------------------------------- the list

/**
 * Every category with its question counts, for the admin panel. Not
 * category_counts(): that one is public, counts only live questions, and is
 * what the rest of the site reads. This one shows the drafts, which is what
 * tells an admin whether a category is actually ready to appear.
 */
create or replace function public.admin_categories()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare out_json jsonb;
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', c.id,
           'slug', c.slug,
           'name', c.name,
           'sort_order', c.sort_order,
           'live',  coalesce(n.live, 0),
           'draft', coalesce(n.draft, 0),
           'total', coalesce(n.total, 0)
         ) order by c.sort_order, c.name), '[]'::jsonb)
    into out_json
    from public.categories c
    left join (
      select q.category_id,
             count(*)                                   as total,
             count(*) filter (where q.status = 'live')  as live,
             count(*) filter (where q.status <> 'live') as draft
      from public.questions q
      group by q.category_id
    ) n on n.category_id = c.id;

  return out_json;
end;
$$;

revoke all on function public.admin_categories() from public, anon;
grant execute on function public.admin_categories() to authenticated;

-- ---------------------------------------------------------------- the save

/**
 * Create a category, or rename one. p_id null means create.
 *
 * Changing a slug changes the address of that category's generated page and
 * of any link anyone has saved. It is allowed — a typo in a brand-new
 * category should be fixable — and the panel says so before it happens.
 */
create or replace function public.admin_save_category(
  p_id int default null,
  p_name text default null,
  p_slug text default null,
  p_sort_order int default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  nm text;
  sl text;
  so int;
  row_out public.categories;
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;

  nm := btrim(coalesce(p_name, ''));
  if nm = '' then
    raise exception 'A category needs a name.' using errcode = '22023';
  end if;
  if length(nm) > 40 then
    raise exception 'That name is too long: 40 characters at most.' using errcode = '22023';
  end if;

  -- An empty address box means "work it out from the name", which is what it
  -- should be almost every time.
  sl := coalesce(public.category_slug(p_slug), public.category_slug(nm));
  if sl is null then
    raise exception 'That name has no letters or numbers in it to make an address from.'
      using errcode = '22023';
  end if;

  if exists (select 1 from public.categories c
              where c.slug = sl and (p_id is null or c.id <> p_id)) then
    raise exception 'There is already a category at "%".', sl using errcode = '23505';
  end if;

  if p_id is null then
    -- New ones go on the end rather than silently landing at 0, which is
    -- where every seeded category that was never given an order already is.
    so := coalesce(p_sort_order,
                   (select coalesce(max(sort_order), 0) + 10 from public.categories));

    insert into public.categories (slug, name, sort_order)
    values (sl, nm, so)
    returning * into row_out;
  else
    update public.categories
       set slug = sl,
           name = nm,
           sort_order = coalesce(p_sort_order, sort_order)
     where id = p_id
    returning * into row_out;

    if not found then
      raise exception 'No such category.' using errcode = '22023';
    end if;
  end if;

  return jsonb_build_object(
    'id', row_out.id, 'slug', row_out.slug,
    'name', row_out.name, 'sort_order', row_out.sort_order);
end;
$$;

revoke all on function public.admin_save_category(int, text, text, int) from public, anon;
grant execute on function public.admin_save_category(int, text, text, int) to authenticated;

-- -------------------------------------------------------------- the delete

/**
 * Remove an empty category. questions.category_id is NOT NULL with no
 * cascade, so deleting one that holds questions would fail on the constraint
 * anyway; refusing here means the panel can say how many are in the way
 * instead of showing a foreign key error.
 */
create or replace function public.admin_delete_category(p_id int)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  c public.categories;
  n int;
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;

  select * into c from public.categories where id = p_id;
  if not found then
    raise exception 'No such category.' using errcode = '22023';
  end if;

  select count(*) into n from public.questions where category_id = c.id;
  if n > 0 then
    raise exception '% still holds % question(s), drafts included. Move or delete them first.',
      c.name, n using errcode = '23503';
  end if;

  delete from public.categories where id = c.id;

  return jsonb_build_object('deleted', c.slug);
end;
$$;

revoke all on function public.admin_delete_category(int) from public, anon;
grant execute on function public.admin_delete_category(int) to authenticated;

-- ------------------------------------------------------------------- check

select p.proname,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated_ok,
       has_function_privilege('anon', p.oid, 'execute')          as anon_ok
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('category_slug', 'admin_categories',
                    'admin_save_category', 'admin_delete_category')
order by p.proname;
