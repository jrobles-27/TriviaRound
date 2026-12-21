-- Trivia Round — questions that give their own answer away.
--
--   python tools/run_sql.py tools/answer_leaks.sql --csv audit/answer-leaks.csv
--
-- A question leaks when a distinctive word appears in the prompt AND in the
-- correct option AND in none of the wrong ones. The last condition is the one
-- that matters: "Which Studio Ghibli film has the character Totoro?" answered
-- by "My Neighbour Totoro" is a giveaway, but it would be fair if every
-- option carried Totoro, because then the word picks out nothing.
--
-- What counts as distinctive is decided by the bank, not by a stopword list
-- somebody has to maintain. A word is scored by how many prompts it appears
-- in: "totoro" is in one, "coriander" in one, while "which", "film" and
-- "state" are in hundreds and drop out on their own. `rarest` is that count
-- for the most distinctive leaking word, so it doubles as a confidence
-- ranking — the smaller the number, the more certainly this is a real leak.
--
--   rarest 1-3    almost always a proper noun; a genuine giveaway
--   rarest 4-39   usually a generic word ("large", "international") that
--                 happens to be in both; read before changing anything
--
-- Only live questions are checked: a draft is not in front of anyone yet.
--
-- Questions listed in question_leak_ok are skipped — somebody has read them
-- and decided the shared word gives nothing away. A rewrite clears that row
-- (see supabase/leak-review.sql), so the pass never outlives the wording it
-- was given for.

-- True/false questions are left out. The format puts both words in the prompt
-- and one of them is always the answer, so every one of them trips the rule
-- while giving nothing away. Seventeen showed up before this line existed.

with live as (
  select id, prompt, options, correct_index, category_id
  from public.questions
  where status = 'live'
    and lower(btrim(prompt)) not like 'true or false%'
    and id not in (select question_id from public.question_leak_ok)
),
-- Every word of every prompt, lowercased and stripped of punctuation.
-- Four letters and up: shorter words carry no information here.
pw as (
  select l.id, w.word
  from live l,
       lateral regexp_split_to_table(
         lower(regexp_replace(l.prompt, '[^a-zA-Z0-9 ]', ' ', 'g')), '\s+') as w(word)
  where length(w.word) >= 4
),
df as (
  select word, count(distinct id) as docs from pw group by word
),
ow as (
  select l.id, o.idx, w.word
  from live l,
       lateral unnest(l.options) with ordinality as o(opt, idx),
       lateral regexp_split_to_table(
         lower(regexp_replace(o.opt, '[^a-zA-Z0-9 ]', ' ', 'g')), '\s+') as w(word)
  where length(w.word) >= 4
),
correct as (
  select ow.id, ow.word from ow
  join live l on l.id = ow.id and ow.idx = l.correct_index + 1
),
others as (
  select ow.id, ow.word from ow
  join live l on l.id = ow.id and ow.idx <> l.correct_index + 1
),
flagged as (
  select c.id,
         array_agg(distinct c.word order by c.word) as leak_words,
         min(df.docs) as rarest
  from correct c
  join pw on pw.id = c.id and pw.word = c.word
  join df on df.word = c.word and df.docs < 40
  where not exists (select 1 from others o where o.id = c.id and o.word = c.word)
  group by c.id
)
select f.rarest,
       f.leak_words,
       l.id,
       cat.name as category,
       l.prompt,
       l.options[l.correct_index + 1] as answer,
       l.options
from flagged f
join live l on l.id = f.id
join public.categories cat on cat.id = l.category_id
order by f.rarest, cat.name, l.id;
