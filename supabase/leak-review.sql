-- Trivia Round — questions the leak audit flags that are fine as they are.
--
-- Run once; safe to run twice. Not part of the run order, but it must exist
-- before tools/answer_leaks.sql is run again, or the audit will keep handing
-- back questions somebody has already read and passed.
--
-- The audit's loose bands flag a word that is in the prompt and the right
-- option and no wrong one, but that identifies nothing: "Which wall separated
-- East and West Berlin until 1989?" cannot avoid the word Berlin, and the
-- question is still fair, because knowing the wall is the Berlin Wall is the
-- question. There is no rule that separates those from real giveaways — it
-- takes reading — so the reading is recorded here rather than repeated.
--
-- A row means: a person looked at this question and decided the shared word
-- gives nothing away. Changing the question clears the row, because the
-- judgement was about the wording that existed when it was made.

create table if not exists public.question_leak_ok (
  question_id  bigint primary key references public.questions(id) on delete cascade,
  note         text,
  prompt_seen  text not null,
  reviewed_at  timestamptz not null default now()
);

-- No policy: the audit runs as the owner through the Management API, and no
-- client has any business reading it.
alter table public.question_leak_ok enable row level security;

-- Clears itself when the question is rewritten, so a pass on one wording is
-- never mistaken for a pass on the next.
create or replace function public.clear_leak_ok()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.prompt is distinct from old.prompt
     or new.options is distinct from old.options
     or new.correct_index is distinct from old.correct_index then
    delete from public.question_leak_ok where question_id = new.id;
  end if;
  return new;
end;
$$;

drop trigger if exists questions_clear_leak_ok on public.questions;
create trigger questions_clear_leak_ok
  after update on public.questions
  for each row execute function public.clear_leak_ok();

revoke all on function public.clear_leak_ok() from public, anon, authenticated;

select to_regclass('public.question_leak_ok') as table_exists,
       (select count(*) from public.question_leak_ok) as reviewed;
