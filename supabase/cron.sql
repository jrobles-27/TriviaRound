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

select jobid, jobname, schedule, active from cron.job order by jobid;
