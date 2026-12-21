-- Trivia Round — answer leaks, batch 12, the last of them.
-- One-off; not part of the run order.
--
-- A third European Central Bank and a third Ayala Corporation, both split
-- from their twins, plus a god who lent his name to a planet named after him.

update public.questions set prompt =
  'Which noodle dish is traditionally finished at the table with crushed peanuts and a wedge of lime?'
 where id = 8246;

update public.questions set prompt =
  'Which Filipino conglomerate, founded in 1834, began as a distillery?'
 where id = 8270;

update public.questions set prompt =
  'Which institution sets the benchmark interest rate for the euro area?'
 where id = 8277;

update public.questions set prompt =
  'Which Roman god of war lent his name to the fourth planet from the Sun?'
 where id = 8283;

select count(*) as rewritten
from public.questions
where id in (8246, 8270, 8277, 8283) and updated_at > created_at;
