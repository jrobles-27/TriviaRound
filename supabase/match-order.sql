-- Trivia Round — who answered first, and what each answer was worth.
--
-- Run after room-host.sql, which is where the live room_state() comes from.
-- Part of the run order.
--
-- Two fields per player, both of them things the room already knew and simply
-- never said:
--
--   answer_order  1 for the first player to submit on the current question,
--                 2 for the second, and so on. Null for anyone who has not
--                 answered yet.
--   last_points   what the revealed question was worth to that player. Null
--                 outside the reveal, like last_correct.
--
-- answer_order is deliberately live, visible as each player locks in, because
-- that is the whole point of it: the room watches the order fill up. It is
-- safe to show early because submission order says nothing about who was
-- right -- the first answer in is as likely to be wrong as any other. The
-- rule this file must not break is the one in match-reveal.sql: nothing that
-- hints at correctness before reveal_at. Order does not.
--
-- last_points is guarded by shown_qid, exactly as last_correct is, so it is
-- null for everyone until the reveal opens.
--
-- Ordered by answered_at. In a match everyone sees the question at the same
-- instant, since round_started_at is the server's, so wall-clock order and
-- time-taken order are the same thing; answered_at is the literal reading of
-- "who got it in first" and needs no tie-break beyond row_number().

create or replace function public.room_state(p_room_id integer)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  rm public.rooms;
  me uuid := auth.uid();
  qid bigint;                -- the live question, if there is one
  answered boolean := false;
  pending boolean := false;  -- the ten seconds before question one
  revealing boolean := false;
  deadline timestamptz;
  reveal_at timestamptz;
  shown_qid bigint;          -- the question whose result is on show
  counted bigint[];          -- questions whose points may be displayed
  total_q int;
begin
  perform public.reap_room(p_room_id);

  select * into rm from public.rooms where id = p_room_id;
  if not found then
    raise exception 'No such room.' using errcode = '22023';
  end if;

  total_q := coalesce(array_length(rm.question_ids, 1), 0);

  pending := rm.status = 'playing'
             and rm.starts_at is not null
             and now() < rm.starts_at;

  if rm.status = 'playing' and not pending and total_q > rm.current_index then
    qid := rm.question_ids[rm.current_index + 1];
    select exists (
      select 1 from public.room_answers
       where room_id = rm.id and user_id = me and question_id = qid
    ) into answered;

    if rm.round_started_at is not null then
      deadline  := rm.round_started_at + make_interval(secs => rm.seconds_per_question);
      reveal_at := deadline + interval '1 second';
      revealing := now() > reveal_at;
    end if;
  end if;

  -- A question's points become public when its reveal opens, and not before.
  -- Everything already past counts; the live one counts only once revealed.
  if rm.status = 'finished' then
    counted   := rm.question_ids[1:total_q];
    shown_qid := rm.question_ids[total_q];
  elsif revealing then
    counted   := rm.question_ids[1:rm.current_index + 1];
    shown_qid := qid;
  else
    counted   := rm.question_ids[1:rm.current_index];
    shown_qid := null;
  end if;

  update public.room_players set last_seen = now()
   where room_id = rm.id and user_id = me;

  return jsonb_build_object(
    'room_id', rm.id,
    'code', rm.code,
    'status', rm.status,
    'is_host', rm.host_id = me,
    'in_room', exists (select 1 from public.room_players
                        where room_id = rm.id and user_id = me),
    'locked', exists (select 1 from public.room_pass rpw where rpw.room_id = rm.id),
    'question_count', rm.question_count,
    'seconds_per_question', rm.seconds_per_question,
    'total', case when total_q > 0 then total_q else rm.question_count end,
    'index', rm.current_index,
    -- The page compares these against server_now, not against the clock on
    -- the machine it is running on. A browser a few seconds fast used to see
    -- every question open already expired.
    'server_now', now(),
    'starts_at', case when pending then rm.starts_at else null end,
    'deadline', deadline,
    'reveal_at', reveal_at,
    'next_at', case when reveal_at is null then null
                    else reveal_at + interval '5 seconds' end,
    'revealing', revealing,
    'i_answered', answered,
    'question', case when qid is null then null
                     else (public.safe_questions(array[qid]) -> 0) end,
    'players', coalesce((
      select jsonb_agg(jsonb_build_object(
               'username', p.username,
               'avatar_url', p.avatar_url,
               'score', coalesce(v.pts, 0),
               'correct', coalesce(v.ok, 0),
               'is_me', rp.user_id = me,
               'is_host', rp.user_id = rm.host_id,
               'answered', qid is not null and exists (
                 select 1 from public.room_answers ra
                  where ra.room_id = rm.id and ra.user_id = rp.user_id
                    and ra.question_id = qid),
               -- Where this player came in the race to answer the question
               -- that is live now. Null until they answer.
               'answer_order', ordr.ord,
               -- true, false, or null for no answer. Null for everyone while
               -- the question is still live.
               'last_correct', case when shown_qid is null then null else (
                 select ra.is_correct from public.room_answers ra
                  where ra.room_id = rm.id and ra.user_id = rp.user_id
                    and ra.question_id = shown_qid) end,
               -- What the revealed question was worth to them. Held back
               -- until the reveal, same as last_correct.
               'last_points', case when shown_qid is null then null else (
                 select ra.points from public.room_answers ra
                  where ra.room_id = rm.id and ra.user_id = rp.user_id
                    and ra.question_id = shown_qid) end
             ) order by coalesce(v.pts, 0) desc, rp.joined_at)
      from public.room_players rp
      join public.profiles p on p.id = rp.user_id
      left join (
        select ra.user_id,
               sum(ra.points)                        as pts,
               count(*) filter (where ra.is_correct) as ok
        from public.room_answers ra
        where ra.room_id = rm.id and ra.question_id = any (counted)
        group by ra.user_id
      ) v on v.user_id = rp.user_id
      left join (
        -- The running order on the live question. qid is null between
        -- questions, and then this join contributes nothing.
        select ra.user_id,
               row_number() over (order by ra.answered_at) as ord
        from public.room_answers ra
        where ra.room_id = rm.id and ra.question_id = qid
      ) ordr on ordr.user_id = rp.user_id
      where rp.room_id = rm.id), '[]'::jsonb)
  );
end;
$$;

alter function public.room_state(int) volatile;
grant execute on function public.room_state(int) to anon, authenticated;

select 'room_state now reports answer_order and last_points' as done;
