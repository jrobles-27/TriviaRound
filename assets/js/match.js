import {
  IS_DEMO, listRooms, sweepRooms, joinRoom, leaveRoom, configureRoom, startRoom,
  roomState, roomReveal, advanceRoom, submitRoomAnswer, subscribeLobby, subscribeRoom, getSession,
  getCategories,
} from './api.js';
import { $, el, clear, DOTS, paintAccount, showState, showError, avatarMarkup, mascot } from './ui.js';

const CIRC = 119.38;
const LETTERS = ['A', 'B', 'C', 'D'];

const roomId = Number(new URLSearchParams(location.search).get('room')) || null;

const live = {
  state: null,
  renderedIndex: -1,
  picked: null,
  answeredAt: 0,
  shownAt: 0,
  advancing: false,
  unsub: null,
  poll: null,
  tick: null,
};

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
  return Math.max(0, Date.parse(s.starts_at) - Date.now());
}

/* -------------------------------------------------------------- room */

function show(id, on) {
  const node = $(id);
  if (node) node.hidden = !on;
}

function renderPlayers(s) {
  const box = clear($('players'));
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
        s.status === 'playing' && p.answered
          ? el('span', { class: 'badge badge--on', text: 'In' })
          : null,
        el('span', { class: 'player__score', text: String(p.score) }),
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

async function answer(i) {
  const s = live.state;
  if (!s || s.i_answered || live.answeredAt) return;

  live.picked = i;
  live.answeredAt = Date.now();

  [...$('q-options').children].forEach((node, n) => {
    node.classList.toggle('option--picked', n === i);
    node.disabled = true;
  });

  try {
    await submitRoomAnswer(
      s.room_id,
      s.question.id,
      i,
      Math.round(performance.now() - live.shownAt)
    );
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
 * deadline has passed, so this can be called freely — the gate is server
 * side, not a promise the client makes to itself.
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
  $('points-note').textContent = picked == null ? 'No answer'
    : picked === res.correct_index ? 'Correct' : 'Wrong';
}

function paintTimer(s) {
  if (s.status !== 'playing' || !s.deadline) {
    $('timer-num').textContent = '—';
    $('timer-arc').setAttribute('stroke-dashoffset', String(CIRC));
    return 0;
  }
  const total = s.seconds_per_question;
  const left = Math.max(0, (new Date(s.deadline).getTime() - Date.now()) / 1000);
  $('timer-num').textContent = String(Math.ceil(left));
  $('timer-arc').setAttribute('stroke-dashoffset', String(CIRC * (1 - Math.min(1, left / total))));
  return left;
}

async function maybeAdvance(s, left) {
  if (live.advancing || s.status !== 'playing') return;

  // Only the clock ends a question. Everyone having answered used to cut it
  // short, which turned a 15-second question into however long the slowest
  // player took and dropped the reveal on people mid-read. advance_room()
  // enforces this too; asking early just wastes a request.
  if (left > 0.4) {
    await showRevealIfDue(s);
    return;
  }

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

  // The round is started but not running: the ten seconds between the host
  // pressing the button and question one.
  const pre = startsIn(s) > 0;

  $('eyebrow').textContent = `Room ${s.code}`;
  $('title').textContent =
    pre ? 'Get Ready' :
    s.status === 'playing' ? `Question ${s.index + 1} of ${s.total}` :
    s.status === 'finished' ? 'Round Complete' : 'Waiting Room';

  $('subtitle').textContent = `${s.players.length} Players`;
  $('submeta').textContent = `${s.question_count} questions · ${s.seconds_per_question}s each`;
  $('round-note').textContent = s.status === 'playing' ? `${s.index + 1} / ${s.total}` : '';
  $('progress-line').textContent =
    s.status === 'playing' ? `Question ${s.index + 1}` :
    s.status === 'finished' ? 'Finished' : 'Not started';
  $('progress-sub').textContent =
    s.status === 'playing' ? `${s.players.filter((p) => p.answered).length} of ${s.players.length} answered` : '';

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

  if (s.status === 'open' && s.is_host) {
    // A match against nobody is not a match, and start_room() refuses one.
    // Saying so beats letting the host press the button and read an error.
    const enough = s.players.length >= 2;
    $('start').disabled = !enough;
    $('start-note').textContent = enough
      ? '' : `Waiting for one more player — share room ${s.code}.`;
    $('setup-note').textContent = s.locked ? 'You are the host · private' : 'You are the host';
  }

  if (s.status === 'open' && !s.is_host) {
    $('waiting-note').textContent =
      `The host is setting up ${s.question_count} questions at ${s.seconds_per_question} seconds each.`;
  }

  if (s.status === 'playing' && !pre && s.index !== live.renderedIndex) {
    renderQuestion(s);
  }

  if (s.status === 'playing') {
    $('answered-note').textContent =
      `${s.players.filter((p) => p.answered).length} of ${s.players.length} answered`;
  }

  if (s.status === 'finished') {
    const ol = clear($('final'));
    s.players.forEach((p, i) => {
      ol.append(
        el('li', {}, [
          el('span', { class: `rank__n rank__n--${i + 1}`, text: String(i + 1) }),
          el('span', { class: 'rank__name', text: p.username + (p.is_me ? ' (you)' : '') }),
          el('span', { class: 'rank__score', text: `${p.correct} correct · ${p.score}` }),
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
  const nth = (n) => {
    const s10 = n % 10;
    const s100 = n % 100;
    if (s10 === 1 && s100 !== 11) return `${n}st`;
    if (s10 === 2 && s100 !== 12) return `${n}nd`;
    if (s10 === 3 && s100 !== 13) return `${n}rd`;
    return `${n}th`;
  };

  let headline;
  if (total === 1) headline = 'Round complete.';
  else if (place === 1 && !tied) headline = 'You won.';
  else if (place === 1) headline = `You tied for first.`;
  else if (place <= Math.ceil(total / 2)) headline = `You came ${nth(place)} of ${total}.`;
  else if (place === total) headline = `You came last of ${total}.`;
  else headline = `You came ${nth(place)} of ${total}. Nice try.`;

  const detail = `${me.correct} of ${s.total} correct · ${me.score} points`;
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
    render(await roomState(roomId));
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

  $('lobby').hidden = true;
  $('room').hidden = false;

  clear($('head-actions')).append(
    el('a', { class: 'btn', href: 'match.html', text: 'All Rooms' })
  );

  // The host picks the subjects. Nothing ticked means the whole bank, which
  // is why an empty selection is the default rather than an error.
  const chosenCats = new Set();
  const cats = await getCategories().catch(() => []);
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

    maybeAdvance(s, paintTimer(s));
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

window.addEventListener('beforeunload', () => {
  if (live.unsub) live.unsub();
  clearInterval(live.poll);
  clearInterval(live.tick);
});

main();
