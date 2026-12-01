-- Trivia Round -- TRUE and FALSE, in capitals, back to Yes and No.
--
-- A spreadsheet reads True and False as booleans and writes them back
-- shouting, so 93 two-option rows offered TRUE and FALSE. Every one of
-- them is a yes/no question, and 91 other rows of that exact shape already
-- answered Yes and No -- the bank was split between two conventions for one
-- kind of question, and one half was in capitals.
--
-- Replaces the values inside the options array, so correct_index keeps
-- pointing at the same answer. Only touches rows whose two options are
-- exactly these. Safe to run twice.

update public.questions
   set options = array_replace(array_replace(options, 'TRUE', 'Yes'),
                               'FALSE', 'No')
 where options = array['TRUE', 'FALSE']
    or options = array['FALSE', 'TRUE'];

-- Should be zero.
select count(*) as still_shouting
from public.questions q, unnest(q.options) as o
where o in ('TRUE', 'FALSE');
