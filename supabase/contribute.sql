-- Trivia Round — Contribute: suggestions from players.
--
-- Run after admin.sql. Safe to run twice.
--
-- Separate from `reports`, which is about one specific question being wrong.
-- A suggestion is about the site: a question to add, a category that is
-- missing, a feature, or something broken.

create table if not exists public.suggestions (
  id         bigserial primary key,
  user_id    uuid references public.profiles(id) on delete set null,
  kind       text not null check (kind in ('question', 'category', 'feature', 'problem', 'other')),
  title      text not null check (length(trim(title)) between 3 and 140),
  body       text not null check (length(trim(body)) between 10 and 4000),
  status     text not null default 'new' check (status in ('new', 'reading', 'accepted', 'declined', 'done')),
  created_at timestamptz not null default now()
);

create index if not exists suggestions_queue_idx on public.suggestions (status, created_at desc);

alter table public.suggestions enable row level security;

-- You may file one, and read your own back. Everything else is the admin's.
drop policy if exists suggestions_insert on public.suggestions;
create policy suggestions_insert on public.suggestions
  for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists suggestions_read_own on public.suggestions;
create policy suggestions_read_own on public.suggestions
  for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists suggestions_admin on public.suggestions;
create policy suggestions_admin on public.suggestions
  for all using (public.is_admin()) with check (public.is_admin());

grant select, insert on public.suggestions to authenticated;
grant usage, select on sequence public.suggestions_id_seq to authenticated;

/** File a suggestion. Rate-limited to five an hour, per person. */
create or replace function public.add_suggestion(p_kind text, p_title text, p_body text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  recent int;
  new_id bigint;
begin
  if auth.uid() is null then
    raise exception 'Sign in to send a suggestion.' using errcode = '28000';
  end if;

  select count(*) into recent
  from public.suggestions
  where user_id = auth.uid() and created_at > now() - interval '1 hour';

  if recent >= 5 then
    raise exception 'That is five in an hour — give it a little while.' using errcode = '22023';
  end if;

  insert into public.suggestions (user_id, kind, title, body)
  values (auth.uid(), lower(trim(p_kind)), trim(p_title), trim(p_body))
  returning id into new_id;

  return jsonb_build_object('id', new_id, 'ok', true);
end;
$$;

grant execute on function public.add_suggestion(text, text, text) to authenticated;

/** The admin queue. */
create or replace function public.admin_suggestions(p_status text default null, p_limit int default 100)
returns table (id bigint, kind text, title text, body text, status text,
               username text, created_at timestamptz)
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
    select s.id, s.kind, s.title, s.body, s.status, p.username, s.created_at
    from public.suggestions s
    left join public.profiles p on p.id = s.user_id
    where (p_status is null or p_status = 'all' or s.status = p_status)
    order by s.created_at desc
    limit least(greatest(coalesce(p_limit, 100), 1), 500);
end;
$$;

create or replace function public.admin_set_suggestion_status(p_id bigint, p_status text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'Admins only.' using errcode = '42501';
  end if;
  update public.suggestions set status = p_status where id = p_id;
end;
$$;

grant execute on function public.admin_suggestions(text, int) to authenticated;
grant execute on function public.admin_set_suggestion_status(bigint, text) to authenticated;

select count(*) as suggestions_table from information_schema.tables where table_name = 'suggestions';
