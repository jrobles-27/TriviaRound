-- Trivia Round — scheduled jobs.
--
-- Run this after the other six files. Safe to run twice: each job is
-- unscheduled by name first, so re-running replaces rather than duplicates.
--
-- pg_cron reads its schedules in UTC on Supabase, so Manila times are written
-- here as UTC minus 8.

create extension if not exists pg_cron;

-- ------------------------------------------------- tomorrow's daily round
-- 23:50 Manila. build_daily_set() creates a day's questions on first request
-- anyway, so this is not load-bearing — it just means the first player after
-- midnight is not the one who waits while ten questions are chosen.

select cron.unschedule('build-tomorrows-round')
 where exists (select 1 from cron.job where jobname = 'build-tomorrows-round');

select cron.schedule(
  'build-tomorrows-round',
  '50 15 * * *',
  $job$ select public.build_daily_set((now() at time zone 'Asia/Manila')::date + 1); $job$
);

-- ------------------------------------------------------ free dead rooms
-- Every minute. There are only twelve rooms and they are reset rather than
-- created, so an abandoned one is a slot nobody can use: somebody opens a
-- room, closes the tab, and it stays occupied forever.
--
-- sweep_rooms() resets any room whose players have all been gone for 90
-- seconds, or that finished more than 10 minutes ago. It is cheap and does
-- nothing when there is nothing to do. match.js also calls it when the lobby
-- loads, which covers the gap between ticks; this job covers the case where
-- nobody is looking.

select cron.unschedule('sweep-dead-rooms')
 where exists (select 1 from cron.job where jobname = 'sweep-dead-rooms');

select cron.schedule(
  'sweep-dead-rooms',
  '* * * * *',
  $job$ select public.sweep_rooms(); $job$
);

select jobid, jobname, schedule, active from cron.job order by jobid;
