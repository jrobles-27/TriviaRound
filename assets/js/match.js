import {
  IS_DEMO, listRooms, sweepRooms, joinRoom, leaveRoom, configureRoom, startRoom,
  roomState, roomReveal, advanceRoom, submitRoomAnswer, subscribeLobby, subscribeRoom, getSession,
  getCategories,
} from './api.js';
// fmtFullScore, not fmtScore: a match shows scores in full. See the comment
// on the scoreboard row in renderPlayers().
import { $, el, clear, DOTS, paintAccount, showState, showError, avatarMarkup, mascot, fmtFullScore } from './ui.js';

const CIRC = 119.38;
const LETTERS = ['A', 'B', 'C', 'D'];

/** 1 → 1st. Used for the answer order and for the final placing. */
function ordinal(n) {
  const s10 = n % 10;
  const s100 = n % 100;
  if (s10 === 1 && s100 !== 11) return `${n}st`;
  if (s10 === 2 && s100 !== 12) return `${n}nd`;
  if (s10 === 3 && s100 !== 13) return `${n}rd`;
  return `${n}th`;
}
/** How long the answer stays up between questions. advance_room() agrees. */
const REVEAL_SECONDS = 5;

const roomId = Number(new URLSearchParams(location.search).get('room')) || null;

const live = {
  state: null,
  renderedIndex: -1,
  picked: null,
  answeredAt: 0,
  shownAt: 0,
  advancing: false,
  /** server time minus this machine's time, in ms. See serverNow(). */
  skew: 0,
  unsub: null,
  poll: null,
  tick: null,
};

/**
 * Now, as the database would report it.
 *
 * Every deadline in a match comes from the server, and comparing those against
 * Date.now() means trusting whatever the clock on this machine says. A browser
 * a few seconds fast saw each new question as already expired and asked to
 * advance immediately; a slow one kept answering after the cut-off and scored
 * nothing. room_state() carries server_now for exactly this.
 */
function serverNow() {
  return Date.now() + live.skew;
}

/** Stop polling. Used when this page is done with the room. */
function stopLoops() {
  if (live.unsub) { live.unsub(); live.unsub = null; }
  clearInterval(live.poll);
  clearInterval(live.tick);
  live.poll = null;
  live.tick = null;
}

/**
 * The room no longer has us in it. A room drops anyone who has not reported
 * in for ninety seconds — see reap_room() — so a tab that was asleep, or a
 * connection that dropped, comes back to this. Slip back in while the room
 * is still open; say so plainly once it is not.
 */
function handleDropped(s) {
  live.rejoins = live.rejoins ?? 0;

  if (s.status === 'open' && live.rejoins < 2) {
    if (live.rejoining) return;
    live.rejoining = true;
    live.rejoins += 1;
    joinRoom(roomId, live.pass)
      .then(() => refresh())
      .catch(() => { location.href = 'match.html'; })
      .finally(() => { live.rejoining = false; });
    return;
  }

  stopLoops();
  $('room').hidden = true;
  $('lobby').hidden = false;
  showState($('lobby'), 'You are no longer in this room',
    s.status === 'playing'
      ? 'The round carried on without you.'
      : 'A room lets go of anyone who stops reporting in for ninety seconds.',
    { href: 'match.html', label: 'Back to Rooms' });
}

/** True while the answer to the current question is on show. */
function isRevealing(s) {
  return Boolean(s && s.status === 'playing' && s.reveal_at
                 && serverNow() >= Date.parse(s.reveal_at));
}

/* ------------------------------------------------------------- lobby */

function roomCard(r) {
  const full = r.players >= r.capacity;
  const busy = r.status !== 'open';
  const disabled = full || busy;

  const badge = el('span', {
    class: 'badge' + (!disabled ? ' badge--on' : ''),
    text: busy ? (r.status === 'playing' ? 'In progress' : 'Finishing') : full ? 'Full' : 'Open',
  });

  return el('div', { class: 'card card--pad' }, [
    el('div', { class: 'card__head', style: 'margin-bottom:12px' }, [
      el('span', { class: 'card__title', text: `Room ${r.code}` }),
      el('span', { class: 'card__meta', text: r.locked ? 'Private' : '' }),
      badge,
    ]),
    el('p', {
      class: 'qa__why',
      style: 'margin-bottom:14px',
      text: `${r.players} of ${r.capacity} players · ${r.question_count} questions · ${r.seconds_per_question}s each`
        + (r.host ? ` · host ${r.host}` : ''),
    }),
    el('a', {
      class: 'btn' + (disabled ? '' : ' btn--primary'),
      href: disabled ? '#' : `match.html?room=${r.id}`,
      text: disabled ? 'Unavailable'
        : r.players === 0 ? 'Open and Host'
        : r.locked ? 'Join with Password' : 'Join',
      'aria-disabled': disabled ? 'true' : null,
      onclick: disabled ? (e) => e.preventDefault() : null,
    }),
  ]);
}

async function renderLobby() {
  // Free any room whose players have all gone before listing, so an abandoned
  // one is not shown as occupied. A cron job does this every minute as well;
  // this covers the moment someone is actually looking at the list. It is
  // idempotent, and a failure here must not stop the lobby rendering.
  try {
    await sweepRooms();
  } catch (err) {
    console.error('Room sweep failed, listing anyway:', err);
  }

  let rooms;
  try {
    rooms = await listRooms();
  } catch (err) {
    showError(err);
    return;
  }

  // Twelve rooms listed at once is a wall of mostly-empty cards. What a
  // player wants is either a game to join or a game to start, so show the
  // rooms somebody is actually in, and one button for the rest.
  const joinable = rooms.filter((r) => r.status === 'open' && r.players > 0
                                       && r.players < r.capacity);
  const running = rooms.filter((r) => r.status === 'playing');
  const free = rooms.filter((r) => r.status === 'open' && r.players === 0);
  // A room that has just finished is in none of the buckets above, which is
  // how the counts came to say "11 free" out of twelve. It frees itself a
  // couple of minutes after the last question.
  const finishing = rooms.filter((r) => r.status === 'finished');

  $('subtitle').textContent = joinable.length
    ? `${joinable.length} Room${joinable.length === 1 ? '' : 's'} Waiting`
    : 'No Rooms Waiting';
  $('submeta').textContent = [
    `${free.length} free`,
    running.length ? `${running.length} in progress` : null,
    finishing.length ? `${finishing.length} finishing` : null,
  ].filter(Boolean).join(' · ');

  const box = clear($('lobby'));

  // Create: take the first empty room. The twelve are fixed and recycled, so
  // "creating" one is really claiming an empty one.
  box.append(el('div', { class: 'card card--pad', style: 'margin-bottom:18px' }, [
    el('div', { class: 'card__head', style: 'margin-bottom:10px' }, [
      el('span', { class: 'card__title', text: 'Start a match' }),
      el('span', { class: 'card__meta', text: free.length ? `${free.length} rooms free` : 'All rooms busy' }),
    ]),
    el('p', { class: 'qa__why', style: 'margin-bottom:14px' },
      ['You pick the length, the clock, the categories and a password if you '
       + 'want it private. Up to ten players, and two to start.']),
    free.length
      ? el('a', { class: 'btn btn--primary', href: `match.html?room=${free[0].id}`,
                  text: 'Create Room' })
      : el('span', { class: 'card__meta', text: 'Every room is in use — try again shortly.' }),
  ]));

  if (joinable.length) {
    box.append(el('div', { class: 'card__head' }, [
      el('span', { class: 'card__title', text: 'Waiting for players' }),
    ]));
    const grid = el('div', { class: 'grid' });
    joinable.forEach((r) => grid.append(roomCard(r)));
    box.append(grid);
  }

  if (running.length) {
    box.append(el('p', { class: 'qa__why', style: 'margin-top:18px' },
      [`${running.length} match${running.length === 1 ? '' : 'es'} in progress. `
       + 'Rooms free themselves when they finish.']));
  }

  if (!joinable.length && !free.length && !running.length) {
    showState($('lobby'), 'No rooms right now', 'Try again in a moment.', null);
  }
}

async function startLobby() {
  $('lobby').hidden = false;
  $('room').hidden = true;
  await renderLobby();
  live.unsub = await subscribeLobby(() => renderLobby());
  live.poll = setInterval(renderLobby, 6000);
}

/* ------------------------------------------------------ private rooms */

/**
 * Ask for a room's password and resolve with what was typed. Rendered where
 * the lobby was, because that is where the player came from and where the
 * way out belongs.
 */
function askPassword(note) {
  return new Promise((resolve) => {
    const input = el('input', {
      class: 'input', id: 'room-pass', type: 'password', maxlength: '40',
      autocomplete: 'off', placeholder: 'Room password',
    });
    const send = () => resolve(input.value);

    clear($('lobby')).append(
      el('section', { class: 'card card--pad', style: 'max-width:420px' }, [
        el('div', { class: 'card__head', style: 'margin-bottom:10px' }, [
          el('span', { class: 'card__title', text: 'Private Room' }),
        ]),
        el('p', { class: 'qa__why', style: 'margin-bottom:14px', text: note }),
        el('div', { class: 'field' }, [input]),
        el('div', { style: 'display:flex;gap:10px;flex-wrap:wrap' }, [
          el('button', { type: 'button', class: 'btn btn--primary', text: 'Join Room',
                         onclick: send }),
          el('a', { class: 'btn', href: 'match.html', text: 'Back to Rooms' }),
        ]),
      ])
    );

    input.addEventListener('keydown', (e) => { if (e.key === 'Enter') send(); });
    input.focus();
  });
}

/** Milliseconds until the round actually begins; 0 once it has. */
function startsIn(s) {
  if (!s || s.status !== 'playing' || !s.starts_at) return 0;
  return Math.max(0, Date.parse(s.starts_at) - serverNow());
}

/* -------------------------------------------------------------- room */

function show(id, on) {
  const node = $(id);
  if (node) node.hidden = !on;
}

/**
 * Who got the question that is being revealed, as a tick, a cross or a dash.
 * last_correct is null for everyone until the reveal opens, so there is
 * nothing here to read early.
 */
function markFor(p) {
  if (p.last_correct === true) {
    return el('span', { class: 'mark mark--ok', title: 'Correct', text: '✓' });
  }
  if (p.last_correct === false) {
    return el('span', { class: 'mark mark--no', title: 'Wrong', text: '✗' });
  }
  return el('span', { class: 'mark mark--none', title: 'No answer', text: '–' });
}

function renderPlayers(s) {
  const box = clear($('players'));
  const revealing = isRevealing(s);
  $('player-count').textContent = `${s.players.length} of 10`;
  s.players.forEach((p) => {
    box.append(
      el('div', { class: 'player' + (p.is_me ? ' player--me' : '') }, [
        el('span', {
          class: 'avatar avatar--art',
          style: 'width:30px;height:30px',
          // room_state() has carried avatar_url all along; this drew the
          // generated art regardless, so nobody's chosen picture showed up
          // in a match.
          html: avatarMarkup(p.avatar_url, p.username, 30),
        }),
        el('span', { class: 'player__name', text: p.username + (p.is_me ? ' (you)' : '') }),
        // Only in the waiting room. Once the round starts the host has no
        // powers left, and a third badge on the row is just noise.
        s.status === 'open' && p.is_host
          ? el('span', { class: 'badge badge--host', text: 'Host' })
          : null,
        // While the question is live, who has answered and in what order.
        // While the answer is up, who got it right and what it was worth.
        revealing ? markFor(p)
          : s.status === 'playing' && p.answered
            ? el('span', {
                class: 'badge badge--on',
                // "In 1" for whoever got there first. answer_order is null
                // only if the row says answered without an answer to rank,
                // which should not happen — fall back to a bare In.
                text: p.answer_order ? `In ${p.answer_order}` : 'In',
                title: p.answer_order
                  ? `Answered ${ordinal(p.answer_order)}`
                  : 'Answered',
              })
            : null,
        // What this question earned them, beside the running total. Only on
        // a correct answer: "+0" on a wrong one is just rubbing it in.
        revealing && p.last_correct === true && p.last_points > 0
          ? el('span', { class: 'player__gain', text: `+${Math.round(p.last_points)}` })
          : null,
        // Full numbers here, not the K/M shortening the rest of the site
        // uses. A match is a handful of people watching single questions
        // land, so the exact figure is the point; "2.4K" hides the ten
        // points somebody just took the lead by.
        el('span', { class: 'player__score', text: fmtFullScore(p.score) }),
      ])
    );
  });
}

function renderQuestion(s) {
  const q = s.question;
  if (!q) return;

  live.renderedIndex = s.index;
  live.picked = null;
  live.answeredAt = 0;
  live.shownAt = performance.now();

  const tags = clear($('q-tags'));
  [q.category, ...(q.tags || [])].filter(Boolean).forEach((t, i) => {
    tags.append(
      el('span', { class: 'chip' }, [
        el('span', { class: 'chip__dot', style: `background:${DOTS[i % DOTS.length]}` }),
        el('span', { text: t }),
      ])
    );
  });

  $('q-prompt').textContent = q.prompt;
  $('q-why').hidden = true;
  $('points-note').textContent = '';

  const box = clear($('q-options'));
  (q.options || []).forEach((text, i) => {
    box.append(
      el('button', {
        type: 'button',
        class: 'option',
        onclick: () => answer(i),
      }, [
        el('span', { class: 'option__key', text: LETTERS[i] }),
        el('span', { class: 'option__text', text }),
        el('span', { class: 'option__tag' }),
      ])
    );
  });
}

/**
 * How long this answer took, measured against the server's own deadline
 * rather than from when the question appeared here. The two differ by however
 * late the question arrived — up to a whole poll interval on a bad connection
 * — and that difference was coming straight off the speed bonus.
 */
function msTaken(s) {
  if (!s.deadline) return Math.round(performance.now() - live.shownAt);
  const left = Date.parse(s.deadline) - serverNow();
  return Math.max(0, Math.round(s.seconds_per_question * 1000 - left));
}

async function answer(i) {
  const s = live.state;
  if (!s || s.i_answered || live.answeredAt) return;
  // The answer is already on screen. Nothing to submit, and the server would
  // score it nothing anyway.
  if (isRevealing(s)) return;

  live.picked = i;
  live.answeredAt = Date.now();

  [...$('q-options').children].forEach((node, n) => {
    node.classList.toggle('option--picked', n === i);
    node.disabled = true;
  });

  try {
    await submitRoomAnswer(s.room_id, s.question.id, i, msTaken(s));
    // Locked in, and that is all anyone gets to know yet. The answer arrives
    // from room_reveal() when the clock runs out, at the same moment for
    // everybody — being quick should not mean finding out first.
    [...$('q-options').children].forEach((node, n) => {
      node.classList.toggle('option--picked', n === i);
    });
    const tag = $('q-options').children[i]?.querySelector('.option__tag');
    if (tag) tag.textContent = 'Locked in';
    $('points-note').textContent = 'Waiting for the clock';
  } catch (err) {
    showError(err);
    [...$('q-options').children].forEach((node) => {
      node.disabled = false;
      node.classList.remove('option--picked');
    });
    live.answeredAt = 0;
  }
}

/**
 * Ask the server for the answer. It returns null until the question's
 * late-answer cut-off has passed, so this can be called freely — the gate is
 * server side, not a promise the client makes to itself.
 */
async function showRevealIfDue(s) {
  if (!s || s.status !== 'playing' || !s.question) return;
  if (live.revealedFor === s.question.id) return;

  let r;
  try {
    r = await roomReveal(s.room_id);
  } catch (err) {
    console.error(err);
    return;
  }
  if (!r || r.question_id !== s.question.id) return;

  live.revealedFor = s.question.id;
  reveal(r, live.picked);
}

function reveal(res, picked) {
  [...$('q-options').children].forEach((node, n) => {
    node.disabled = true;
    node.classList.remove('option--picked');
    const tag = node.querySelector('.option__tag');
    tag.textContent = '';
    if (n === res.correct_index) {
      node.classList.add('option--right');
      tag.textContent = 'Correct';
    } else if (n === picked) {
      node.classList.add('option--wrong');
      tag.textContent = 'Your answer';
    }
  });

  if (res.explanation) {
    $('q-why-text').textContent = res.explanation;
    $('q-why').hidden = false;
  }
  // The reveal no longer carries your score — submit_room_answer deliberately
  // says nothing about whether you were right. The scoreboard shows it.
  // picked is null after a reload mid-question too, so i_answered decides
  // between "you did not answer" and "we no longer know what you picked".
  $('points-note').textContent = picked != null
    ? (picked === res.correct_index ? 'Correct' : 'Wrong')
    : live.state?.i_answered ? 'Answered' : 'No answer';
}

/** The clock, which counts the question down and then the reveal. */
function paintTimer(s) {
  const num = $('timer-num');
  const arc = $('timer-arc');

  if (s.status !== 'playing' || !s.deadline) {
    num.textContent = '—';
    arc.setAttribute('stroke-dashoffset', String(CIRC));
    return;
  }

  const revealing = isRevealing(s);
  const until = revealing ? Date.parse(s.next_at) : Date.parse(s.deadline);
  const total = revealing ? REVEAL_SECONDS : s.seconds_per_question;
  const left = Math.max(0, (until - serverNow()) / 1000);

  num.textContent = String(Math.ceil(left));
  arc.setAttribute('stroke-dashoffset', String(CIRC * (1 - Math.min(1, left / total))));
  // Different colour for the five seconds that belong to the answer.
  arc.classList.toggle('timer__fill--reveal', revealing);
}

/**
 * Move the room on to the next question. Only called once the reveal has had
 * its five seconds; advance_room() enforces the same rule, so an early call
 * is a wasted request rather than a short-changed reveal.
 */
async function maybeAdvance(s) {
  if (live.advancing || s.status !== 'playing') return;

  live.advancing = true;
  try {
    await advanceRoom(s.room_id, s.index);
    await refresh();
  } catch (err) {
    console.error(err);
  } finally {
    live.advancing = false;
  }
}

function render(s) {
  live.state = s;

  if (!s.in_room) { handleDropped(s); return; }
  live.rejoins = 0;

  // The round is started but not running: the ten seconds between the host
  // pressing the button and question one.
  const pre = startsIn(s) > 0;
  const revealing = isRevealing(s);

  $('eyebrow').textContent = `Room ${s.code}`;
  $('title').textContent =
    pre ? 'Get Ready' :
    s.status === 'playing' ? `Question ${s.index + 1} of ${s.total}` :
    s.status === 'finished' ? 'Round Complete' : 'Waiting Room';

  $('subtitle').textContent = `${s.players.length} Players`;
  $('submeta').textContent = `${s.question_count} questions · ${s.seconds_per_question}s each`;
  $('round-note').textContent = s.status === 'playing' ? `${s.index + 1} / ${s.total}` : '';
  $('progress-line').textContent =
    revealing ? 'Answer' :
    s.status === 'playing' ? `Question ${s.index + 1}` :
    s.status === 'finished' ? 'Finished' : 'Not started';
  $('progress-sub').textContent =
    revealing ? `Question ${s.index + 1} of ${s.total}` :
    s.status === 'playing'
      ? `${s.players.filter((p) => p.answered).length} of ${s.players.length} answered`
      : '';

  renderPlayers(s);

  // The header clock only belongs there while a question is running.
  show('head-timer', s.status === 'playing' && !pre);
  show('head-side', s.status !== 'playing' || pre);

  show('setup', s.status === 'open' && s.is_host);
  show('waiting', s.status === 'open' && !s.is_host);
  show('countdown', pre);
  show('game', s.status === 'playing' && !pre);
  show('done', s.status === 'finished');

  if (pre) {
    $('count-note').textContent =
      `${s.players.length} players · ${s.total} questions · ${s.seconds_per_question}s each`;
  }

  // Picked up the room because whoever had it went away. Latched, because a
  // note that only survives one render of a page that redraws every 2.5
  // seconds is a note nobody reads.
  if (live.wasHost === false && s.is_host) live.promoted = true;
  live.wasHost = s.is_host;

  if (s.status === 'open' && s.is_host) {
    // A match against nobody is not a match, and start_room() refuses one.
    // Saying so beats letting the host press the button and read an error.
    const enough = s.players.length >= 2;
    $('start').disabled = !enough;
    $('start-note').textContent = enough
      ? '' : `Waiting for one more player — share room ${s.code}.`;
    $('setup-note').textContent =
      live.promoted ? 'The host left — the room is yours'
        : s.locked ? 'You are the host · private'
        : 'You are the host';
  }

  if (s.status === 'open' && !s.is_host) {
    $('waiting-note').textContent =
      `The host is setting up ${s.question_count} questions at ${s.seconds_per_question} seconds each.`;
  }

  if (s.status === 'playing' && !pre && s.index !== live.renderedIndex) {
    renderQuestion(s);
  }

  if (s.status === 'playing') {
    const inNow = s.players.filter((p) => p.answered).length;
    const right = s.players.filter((p) => p.last_correct === true).length;
    $('answered-note').textContent = revealing
      ? `${right} of ${s.players.length} got it`
      : `${inNow} of ${s.players.length} answered`;
  }

  if (s.status === 'finished') {
    const ol = clear($('final'));
    s.players.forEach((p, i) => {
      ol.append(
        el('li', {}, [
          el('span', { class: `rank__n rank__n--${i + 1}`, text: String(i + 1) }),
          el('span', { class: 'rank__name', text: p.username + (p.is_me ? ' (you)' : '') }),
          el('span', { class: 'rank__score', text: `${p.correct} correct · ${fmtFullScore(p.score)}` }),
        ])
      );
    });
    paintVerdict(s);
  }
}

/** Where you came, in words, before the table of everyone else. */
function paintVerdict(s) {
  const box = $('verdict');
  if (!box) return;

  const total = s.players.length;
  const idx = s.players.findIndex((p) => p.is_me);
  if (idx < 0 || !total) { box.hidden = true; return; }

  const me = s.players[idx];
  const place = idx + 1;
  // Players on the same score share a place; coming "third" out of three
  // when all three tied would be a lie.
  const tied = s.players.filter((p) => p.score === me.score).length > 1;
  const nth = ordinal;

  let headline;
  if (total === 1) headline = 'Round complete.';
  else if (place === 1 && !tied) headline = 'You won.';
  else if (place === 1) headline = `You tied for first.`;
  else if (place <= Math.ceil(total / 2)) headline = `You came ${nth(place)} of ${total}.`;
  else if (place === total) headline = `You came last of ${total}.`;
  else headline = `You came ${nth(place)} of ${total}. Nice try.`;

  const detail = `${me.correct} of ${s.total} correct · ${fmtFullScore(me.score)} points`;
  const mood = place === 1 && total > 1 ? 'cheer'
    : place <= Math.ceil(total / 2) ? 'happy' : 'idle';

  box.hidden = false;
  box.innerHTML = `<div class="state" style="padding:22px 12px">
      <div class="state__art">${mascot(mood, { size: 120 })}</div>
      <strong>${headline}</strong>${detail}
    </div>`;
}

async function refresh() {
  // One at a time. A 2.5s poll, a 1s tick and a realtime event can all land
  // together, and overlapping requests are what produced "TypeError: Failed
  // to fetch" mid-match — the browser cancels what piles up.
  if (live.refreshing) return;
  live.refreshing = true;

  try {
    const s = await roomState(roomId);
    // Before render: every deadline it draws is compared against this.
    if (s?.server_now) live.skew = Date.parse(s.server_now) - Date.now();
    render(s);
    live.misses = 0;
  } catch (err) {
    // A dropped request mid-match does not deserve a red bar; the next poll
    // picks it up. Only say something if they keep failing.
    const transient = /failed to fetch|networkerror|load failed|aborted/i
      .test(err?.message ?? '');
    live.misses = (live.misses ?? 0) + 1;

    if (!transient || live.misses >= 4) showError(err);
    else console.warn(`Room refresh dropped (${live.misses}), retrying:`, err.message);
  } finally {
    live.refreshing = false;
  }
}

async function startRoomView() {
  // Join first, with the lobby still showing: a private room asks for its
  // password there. 28P01 is join_room's way of saying the password is
  // missing or wrong — anything else is a real failure.
  let pass = null;
  for (;;) {
    try {
      await joinRoom(roomId, pass);
      break;
    } catch (err) {
      if (err?.code !== '28P01') {
        showState($('lobby'), 'Could not join', err.message, {
          href: 'match.html',
          label: 'Back to Rooms',
        });
        return;
      }
      pass = await askPassword(err.message);
    }
  }
  // Kept so a player the room let go of can slip back in without being asked
  // for the password a second time.
  live.pass = pass;

  $('lobby').hidden = true;
  $('room').hidden = false;

  clear($('head-actions')).append(
    el('a', { class: 'btn', href: 'match.html', text: 'All Rooms' })
  );

  // The host picks the subjects. Nothing ticked means the whole bank, which
  // is why an empty selection is the default rather than an error.
  const chosenCats = new Set();
  // Only subjects with something live in them. start_room() refuses a round
  // it cannot fill, and offering a category that guarantees that refusal is
  // worse than not offering it.
  const cats = (await getCategories().catch(() => []))
    .filter((c) => (c.question_count ?? 0) > 0);
  const catBox = clear($('match-cats'));

  const refreshCats = () => {
    $('cat-note').textContent = chosenCats.size === 0
      ? 'everything'
      : `${chosenCats.size} of ${cats.length}`;
    [...catBox.children].forEach((node) => {
      const on = chosenCats.has(node.dataset.slug);
      node.classList.toggle('chip--on', on);
      node.setAttribute('aria-pressed', String(on));
    });
  };

  cats.forEach((c) => {
    catBox.append(el('button', {
      type: 'button', class: 'chip', 'data-slug': c.slug, 'aria-pressed': 'false',
      onclick: () => {
        if (chosenCats.has(c.slug)) chosenCats.delete(c.slug);
        else chosenCats.add(c.slug);
        refreshCats();
        saveConfig();
      },
    }, [el('span', { class: 'chip__dot' }), c.name]));
  });
  refreshCats();

  $('cats-all').addEventListener('click', () => {
    if (chosenCats.size === cats.length) chosenCats.clear();
    else cats.forEach((c) => chosenCats.add(c.slug));
    refreshCats();
    saveConfig();
  });

  // Only the hash of the password is stored, so there is nothing to read back
  // into the field. Sending null leaves the room's password alone — which is
  // what every category toggle does — and '' takes the lock off.
  let passTouched = false;
  $('qpass').addEventListener('input', () => { passTouched = true; });

  const saveConfig = async () => {
    try {
      await configureRoom(roomId, Number($('qcount').value), Number($('qsecs').value),
        [...chosenCats], passTouched ? $('qpass').value.trim() : null);
      if (passTouched) {
        $('pass-note').textContent = $('qpass').value.trim()
          ? 'Players need this password to join.'
          : 'Anyone can join.';
      }
    } catch (err) {
      console.error(err);
    }
  };

  $('start').addEventListener('click', async () => {
    $('start').disabled = true;
    try {
      await saveConfig();
      await startRoom(roomId);
      await refresh();
    } catch (err) {
      showError(err);
    } finally {
      $('start').disabled = false;
    }
  });

  $('qcount').addEventListener('change', saveConfig);
  $('qsecs').addEventListener('change', saveConfig);
  $('qpass').addEventListener('change', saveConfig);

  $('leave').addEventListener('click', async () => {
    try {
      await leaveRoom(roomId);
    } catch (err) {
      console.error(err);
    }
    location.href = 'match.html';
  });

  await refresh();

  live.unsub = await subscribeRoom(roomId, () => refresh());
  live.poll = setInterval(refresh, 2500);
  live.tick = setInterval(() => {
    const s = live.state;
    if (!s) return;

    const until = startsIn(s);
    if (until > 0) {
      $('count-num').textContent = String(Math.ceil(until / 1000));
      return;
    }

    // The countdown has just run out. room_state() withheld the question
    // while it ran, so ask for it now rather than waiting up to 2.5s for the
    // next poll. Keyed on the timestamp, so this fires once per round.
    if (s.starts_at && live.pulledFor !== s.starts_at) {
      live.pulledFor = s.starts_at;
      refresh();
      return;
    }

    if (s.status !== 'playing') return;

    paintTimer(s);
    if (!isRevealing(s)) return;

    // The question has just closed. The scores and the tick marks only arrive
    // with a room_state, so ask for one now instead of waiting out the poll —
    // otherwise the reveal is up for a second or two before the board agrees
    // with it. Keyed on reveal_at, so once per question.
    if (live.closedFor !== s.reveal_at) {
      live.closedFor = s.reveal_at;
      showRevealIfDue(s);
      refresh();
      return;
    }

    showRevealIfDue(s);

    if (s.next_at && serverNow() >= Date.parse(s.next_at)) maybeAdvance(s);
  }, 250);
}

/* --------------------------------------------------------------- boot */

async function main() {
  await paintAccount();

  if (IS_DEMO) {
    showState(
      $('lobby'),
      'Supabase is not connected',
      'Match needs the database. Add your project URL and anon key in assets/js/config.js.',
      { href: 'index.html', label: 'Back to Home' }
    );
    return;
  }

  if (!(await getSession())) {
    showState(
      $('lobby'),
      'Sign in to play a match',
      'Rooms are tied to accounts so scores can be tracked.',
      { href: 'index.html', label: 'Back to Home' }
    );
    return;
  }

  if (roomId) await startRoomView();
  else await startLobby();
}

// Nothing tells the room we are going: an unload handler cannot be relied on
// to finish a request, and one that fired on a reload would cost the host
// their room. reap_room() notices on its own, ninety seconds later.
window.addEventListener('beforeunload', stopLoops);

main();
