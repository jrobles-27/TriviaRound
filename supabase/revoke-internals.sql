-- Trivia Round — shut the internal functions to clients.
--
-- Run after modes.sql and daily-no-reuse.sql. Safe to run twice.
--
-- Postgres grants EXECUTE on a new function to PUBLIC, and every role
-- inherits PUBLIC. So this, which both schema.sql and modes.sql did:
--
--     revoke all on function public.pick_question(...) from anon, authenticated;
--
-- revokes a grant those roles never had, leaves the PUBLIC grant untouched,
-- and the function stays callable by everyone. has_function_privilege() said
-- `authenticated` could still call it, which is how this was caught.
--
-- pick_question() takes a user id as an argument, so a signed-in player could
-- pass somebody else's and learn, question by question, what that person has
-- answered. build_daily_set() is worse: calling it names tomorrow's round
-- before tomorrow.
--
-- The cure is to revoke from PUBLIC. The functions are SECURITY DEFINER and
-- are still called from inside start_random(), next_question() and so on,
-- which have their own grants; a function called from another function does
-- not need its own EXECUTE for the caller.

revoke all on function public.pick_question(uuid, bigint[], text[]) from public, anon, authenticated;
revoke all on function public.build_daily_set(date) from public, anon, authenticated;
revoke all on function public.reset_room(int) from public, anon, authenticated;

select p.proname,
       has_function_privilege('authenticated', p.oid, 'execute') as authenticated,
       has_function_privilege('anon', p.oid, 'execute')          as anon
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('pick_question', 'build_daily_set', 'reset_room')
order by p.proname;
