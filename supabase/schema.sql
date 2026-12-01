-- Trivia Round — schema, row-level security and the grading functions.
-- Paste the whole file into the Supabase SQL editor and run it once.
--
-- The rule the whole design turns on: a question's correct_index never leaves
-- the database. The browser receives prompts and options only, and grading
-- happens inside submit_answer(). Direct SELECT on `questions` is denied to
-- everyone except admins, so there is no way to read ahead.

-- ---------------------------------------------------------------- profiles

create table if not exists public.profiles (
  id            uuid primary key references auth.users on delete cascade,
  username      text unique not null,
  display_name  text,
  avatar_url    text,
  country       text,
  role          text not null default 'player' check (role in ('player', 'admin')),
  created_at    timestamptz not null default now()
);

-- Give every new Google sign-in a profile with a unique handle.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  base text;
  candidate text;
  n int := 0;
begin
  base := regexp_replace(
    lower(coalesce(new.raw_user_meta_data ->> 'name', split_part(new.email, '@', 1))),
    '[^a-z0-9]+', '', 'g'
  );
  if base = '' or base is null then base := 'player'; end if;
  base := left(base, 20);

  candidate := base;
  while exists (select 1 from public.profiles where username = candidate) loop
    n := n + 1;
    candidate := base || n::text;
  end loop;

  insert into public.profiles (id, username, display_name, avatar_url)
  values (
    new.id,
    candidate,
    new.raw_user_meta_data ->> 'name',
    new.raw_user_meta_data ->> 'avatar_url'
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin'
  );
$$;

-- -------------------------------------------------------------- taxonomy

create table if not exists public.categories (
  id          serial primary key,
  slug        text unique not null,
  name        text not null,
  sort_order  int not null default 0
);

-- Tags cut across categories. "Philippines" is a tag, not a category, so a
-- question can be both History and Philippines.
create table if not exists public.tags (
  id    serial primary key,
  slug  text unique not null,
  name  text not null
);

-- -------------------------------------------------------------- questions

create table if not exists public.questions (
  id             bigserial primary key,
  category_id    int not null references public.categories(id),
  difficulty     text not null default 'medium' check (difficulty in ('easy', 'medium', 'hard')),
  prompt         text not null,
  options        text[] not null,
  correct_index  smallint not null,
  explanation    text,
  source_url     text,
  status         text not null default 'draft' check (status in ('draft', 'live', 'retired')),
  created_by     uuid references public.profiles(id),
  created_at     timestamptz not null default now(),
  constraint options_count check (array_length(options, 1) between 2 and 4),
  constraint correct_in_range check (correct_index >= 0 and correct_index < array_length(options, 1))
);

create index if not exists questions_live_idx on public.questions (status, category_id);

create table if not exists public.question_tags (
  question_id  bigint references public.questions(id) on delete cascade,
  tag_id       int references public.tags(id) on delete cascade,
  primary key (question_id, tag_id)
);

-- ------------------------------------------------------------ daily sets

create table if not exists public.daily_sets (
  play_date     date primary key,
  question_ids  bigint[] not null,
  created_at    timestamptz not null default now()
);

-- The round resets at midnight Manila time, wherever the player is.
create or replace function public.today_manila()
returns date
language sql
stable
as $$ select (now() at time zone 'Asia/Manila')::date; $$;

-- Deterministic: the same date always picks the same ten questions, so this is
-- safe to call repeatedly and safe to run ahead of time from a cron job.
create or replace function public.build_daily_set(p_date date default null)
returns public.daily_sets
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  d date := coalesce(p_date, public.today_manila());
  row_out public.daily_sets;
begin
  select * into row_out from public.daily_sets where play_date = d;
  if found then return row_out; end if;

  insert into public.daily_sets (play_date, question_ids)
  select d, array_agg(id order by ord)
  from (
    select id, md5(id::text || d::text) as ord
    from public.questions
    where status = 'live'
    order by md5(id::text || d::text)
    limit 10
  ) picked
  returning * into row_out;

  return row_out;
end;
$$;

-- -------------------------------------------------------------- attempts

create table if not exists public.attempts (
  id             bigserial primary key,
  user_id        uuid not null references public.profiles(id) on delete cascade,
  mode           text not null check (mode in ('free', 'daily', 'match')),
  play_date      date,
  score          int not null default 0,
  correct_count  int not null default 0,
  answered_count int not null default 0,
  question_ids   bigint[] not null default '{}',
  started_at     timestamptz not null default now(),
  finished_at    timestamptz
);

-- One daily attempt per player per day. Free play is unconstrained because
-- play_date is null there and NULLs do not collide in a unique index.
create unique index if not exists attempts_one_daily
  on public.attempts (user_id, mode, play_date)
  where play_date is not null;

create index if not exists attempts_board_idx on public.attempts (mode, play_date, score desc);

create table if not exists public.answers (
  id           bigserial primary key,
  attempt_id   bigint not null references public.attempts(id) on delete cascade,
  question_id  bigint not null references public.questions(id),
  chosen_index smallint,
  is_correct   boolean not null,
  points       int not null default 0,
  ms_taken     int,
  answered_at  timestamptz not null default now(),
  unique (attempt_id, question_id)
);

create table if not exists public.reports (
  id           bigserial primary key,
  question_id  bigint references public.questions(id) on delete set null,
  user_id      uuid references public.profiles(id) on delete set null,
  reason       text not null check (reason in ('wrong_answer', 'typo', 'ambiguous', 'offensive', 'duplicate', 'other')),
  detail       text,
  status       text not null default 'open' check (status in ('open', 'reviewing', 'resolved', 'rejected')),
  created_at   timestamptz not null default now()
);

-- ------------------------------------------------------- shaping helpers

-- Everything the browser is allowed to know about a question.
create or replace function public.safe_questions(p_ids bigint[])
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  -- The inner column is `obj` and the subquery is `s`, deliberately: name the
  -- column `q` as well and `order by q.ord` stops meaning the subquery.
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
        'tags', coalesce(
          (select jsonb_agg(t.name) from public.question_tags qt
            join public.tags t on t.id = qt.tag_id
           where qt.question_id = qq.id),
          '[]'::jsonb)
      ) as obj
    from public.questions qq
    join public.categories c on c.id = qq.category_id
    where qq.id = any (p_ids)
  ) s;
$$;

-- ------------------------------------------------------------ start a run

create or replace function public.start_daily()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  d date := public.today_manila();
  ds public.daily_sets;
  a public.attempts;
begin
  if auth.uid() is null then
    raise exception 'Sign in to play the daily round.' using errcode = '28000';
  end if;

  ds := public.build_daily_set(d);

  select * into a from public.attempts
   where user_id = auth.uid() and mode = 'daily' and play_date = d;

  if not found then
    insert into public.attempts (user_id, mode, play_date, question_ids)
    values (auth.uid(), 'daily', d, ds.question_ids)
    returning * into a;
  end if;

  return jsonb_build_object(
    'attempt_id', a.id,
    'answered', a.answered_count,
    'score', a.score,
    'finished', a.finished_at is not null,
    'questions', public.safe_questions(a.question_ids)
  );
end;
$$;

create or replace function public.start_free_play(p_category text default null, p_limit int default 10)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  ids bigint[];
  a public.attempts;
  n int := least(greatest(coalesce(p_limit, 10), 1), 25);
begin
  if auth.uid() is null then
    raise exception 'Sign in to play.' using errcode = '28000';
  end if;

  select array_agg(id) into ids from (
    select q.id
    from public.questions q
    join public.categories c on c.id = q.category_id
    where q.status = 'live'
      and (p_category is null or c.slug = p_category)
    order by random()
    limit n
  ) s;

  ids := coalesce(ids, '{}');

  insert into public.attempts (user_id, mode, question_ids)
  values (auth.uid(), 'free', ids)
  returning * into a;

  return jsonb_build_object(
    'attempt_id', a.id,
    'answered', 0,
    'questions', public.safe_questions(ids)
  );
end;
$$;

-- --------------------------------------------------------------- grading

-- The only place a correct answer is ever compared. Points favour accuracy:
-- a correct answer is worth 60 flat plus up to 40 for speed.
create or replace function public.submit_answer(
  p_attempt_id bigint,
  p_question_id bigint,
  p_choice smallint,
  p_ms int default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  a public.attempts;
  q public.questions;
  ok boolean;
  pts int := 0;
  speed numeric;
begin
  select * into a from public.attempts
   where id = p_attempt_id and user_id = auth.uid();
  if not found then
    raise exception 'Attempt not found.' using errcode = '42501';
  end if;
  if a.finished_at is not null then
    raise exception 'This round is already finished.' using errcode = '22023';
  end if;
  if not (p_question_id = any (a.question_ids)) then
    raise exception 'That question is not part of this round.' using errcode = '22023';
  end if;
  if exists (select 1 from public.answers where attempt_id = a.id and question_id = p_question_id) then
    raise exception 'Already answered.' using errcode = '23505';
  end if;

  select * into q from public.questions where id = p_question_id;

  ok := p_choice is not null and p_choice = q.correct_index;

  if ok then
    speed := greatest(0, least(1, 1 - (coalesce(p_ms, 30000)::numeric / 30000)));
    pts := 60 + round(40 * speed);
  end if;

  insert into public.answers (attempt_id, question_id, chosen_index, is_correct, points, ms_taken)
  values (a.id, p_question_id, p_choice, ok, pts, p_ms);

  update public.attempts
     set answered_count = answered_count + 1,
         correct_count  = correct_count + (case when ok then 1 else 0 end),
         score          = score + pts
   where id = a.id;

  return jsonb_build_object(
    'is_correct', ok,
    'correct_index', q.correct_index,
    'explanation', q.explanation,
    'points', pts
  );
end;
$$;

create or replace function public.finish_attempt(p_attempt_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  a public.attempts;
begin
  update public.attempts
     set finished_at = coalesce(finished_at, now())
   where id = p_attempt_id and user_id = auth.uid()
  returning * into a;

  if not found then
    raise exception 'Attempt not found.' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'score', a.score,
    'correct', a.correct_count,
    'answered', a.answered_count
  );
end;
$$;

-- ------------------------------------------------------------ dashboards

create or replace function public.category_counts()
returns table (slug text, name text, question_count bigint)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select c.slug, c.name, count(q.id)
  from public.categories c
  left join public.questions q on q.category_id = c.id and q.status = 'live'
  group by c.slug, c.name, c.sort_order
  order by c.sort_order, c.name;
$$;

create or replace function public.daily_leaderboard(p_limit int default 10, p_date date default null)
returns table (username text, avatar_url text, score int, correct_count int)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.username, p.avatar_url, a.score, a.correct_count
  from public.attempts a
  join public.profiles p on p.id = a.user_id
  where a.mode = 'daily'
    and a.play_date = coalesce(p_date, public.today_manila())
    and a.finished_at is not null
  order by a.score desc, a.finished_at asc
  limit least(greatest(coalesce(p_limit, 10), 1), 100);
$$;

create or replace function public.my_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  uid uuid := auth.uid();
  answered int;
  correct int;
  streak int := 0;
  best_streak int := 0;
  best_rank int;
  recent int[];
begin
  if uid is null then
    return jsonb_build_object('streak', 0, 'best_streak', 0, 'accuracy', null,
                              'answered', 0, 'best_rank', null, 'recent_scores', '[]'::jsonb);
  end if;

  select count(*), count(*) filter (where ans.is_correct)
    into answered, correct
  from public.answers ans
  join public.attempts at2 on at2.id = ans.attempt_id
  where at2.user_id = uid;

  -- Current streak: consecutive days up to today (or yesterday) with a
  -- finished daily round.
  with days as (
    select distinct play_date
    from public.attempts
    where user_id = uid and mode = 'daily' and finished_at is not null
  ),
  islands as (
    select play_date, play_date - (row_number() over (order by play_date))::int as grp
    from days
  ),
  runs as (
    select grp, count(*)::int as len, max(play_date) as last_day
    from islands group by grp
  )
  select coalesce(max(len) filter (where last_day >= public.today_manila() - 1), 0),
         coalesce(max(len), 0)
    into streak, best_streak
  from runs;

  select min(rnk) into best_rank from (
    select a.play_date,
           rank() over (partition by a.play_date order by a.score desc) as rnk,
           a.user_id
    from public.attempts a
    where a.mode = 'daily' and a.finished_at is not null
  ) r where r.user_id = uid;

  select coalesce(array_agg(score order by play_date), '{}')
    into recent
  from (
    select score, play_date
    from public.attempts
    where user_id = uid and mode = 'daily' and finished_at is not null
    order by play_date desc
    limit 10
  ) s;

  return jsonb_build_object(
    'streak', streak,
    'best_streak', best_streak,
    'accuracy', case when answered > 0 then round((correct::numeric / answered) * 100, 1) else null end,
    'answered', answered,
    'best_rank', best_rank,
    'recent_scores', to_jsonb(recent)
  );
end;
$$;

-- --------------------------------------------------------- row-level security

alter table public.profiles      enable row level security;
alter table public.categories    enable row level security;
alter table public.tags          enable row level security;
alter table public.questions     enable row level security;
alter table public.question_tags enable row level security;
alter table public.daily_sets    enable row level security;
alter table public.attempts      enable row level security;
alter table public.answers       enable row level security;
alter table public.reports       enable row level security;

drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select using (true);

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles for update
  using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists categories_read on public.categories;
create policy categories_read on public.categories for select using (true);

drop policy if exists tags_read on public.tags;
create policy tags_read on public.tags for select using (true);

-- No read policy for questions on purpose: only admins, and the SECURITY
-- DEFINER functions above, can reach the answers.
drop policy if exists questions_admin on public.questions;
create policy questions_admin on public.questions for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists question_tags_admin on public.question_tags;
create policy question_tags_admin on public.question_tags for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists daily_sets_admin on public.daily_sets;
create policy daily_sets_admin on public.daily_sets for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists attempts_own on public.attempts;
create policy attempts_own on public.attempts for select using (user_id = auth.uid());

drop policy if exists answers_own on public.answers;
create policy answers_own on public.answers for select
  using (exists (select 1 from public.attempts a where a.id = attempt_id and a.user_id = auth.uid()));

drop policy if exists reports_insert on public.reports;
create policy reports_insert on public.reports for insert to authenticated
  with check (user_id is null or user_id = auth.uid());

drop policy if exists reports_read on public.reports;
create policy reports_read on public.reports for select
  using (user_id = auth.uid() or public.is_admin());

drop policy if exists reports_admin_write on public.reports;
create policy reports_admin_write on public.reports for update
  using (public.is_admin()) with check (public.is_admin());

-- Fill in the reporter automatically so the client cannot spoof it.
create or replace function public.stamp_report_user()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  new.user_id := auth.uid();
  return new;
end;
$$;

drop trigger if exists reports_stamp_user on public.reports;
create trigger reports_stamp_user
  before insert on public.reports
  for each row execute function public.stamp_report_user();

-- ----------------------------------------------------------------- grants

revoke all on function public.build_daily_set(date) from anon, authenticated;

grant execute on function public.today_manila()                                   to anon, authenticated;
grant execute on function public.category_counts()                                to anon, authenticated;
grant execute on function public.daily_leaderboard(int, date)                     to anon, authenticated;
grant execute on function public.my_stats()                                       to authenticated;
grant execute on function public.start_daily()                                    to authenticated;
grant execute on function public.start_free_play(text, int)                       to authenticated;
grant execute on function public.submit_answer(bigint, bigint, smallint, int)     to authenticated;
grant execute on function public.finish_attempt(bigint)                           to authenticated;
