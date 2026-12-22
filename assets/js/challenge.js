/* Challenge: the same questions, set to up to five people, played whenever
 * each of them gets to it.
 *
 * The clock is the server's. start_challenge() writes started_at the first
 * time it is called and submit_challenge_answer() measures the deadline from
 * that, so what this file draws is a readout of the server's deadline, never
 * the authority for it. Reloading mid-run resumes the same minute rather than
 * starting a new one — the server returns the questions already answered and
 * this file skips past them.
 *
 * There is deliberately no call that shows the questions without starting the
 * clock, which is why the list screen never has them.
 */

import {
  searchPlayers, createChallenge, myChallenges, startChallenge,
  submitChallengeAnswer, finishChallenge, challengeStandings,
  getSession, signInWithGoogle,
} from './api.js';
import {
  $, el, clear, paintAccount, showError, avatarMarkup, mascot, fmtFullScore,
} from './ui.js';

/** How long the answer marks stay up before the next question. */
const FEEDBACK_MS = 600;

const state = {
  picked: [],        // usernames chosen for a new challenge
  challengeId: null,
  questions: [],
  index: 0,
  answered: new Set(),
  results: new Map(),   // question id -> was I right
  score: 0,
  correct: 0,
  endsAt: 0,
  tick: null,
  advanceTimer: null,
  shownAt: 0,
  busy: false,
  over: false,
};

/* ---------- the list ---------- */

function statusLabel(c) {
  if (c.my_status === 'done') return `You scored ${fmtFullScore(c.my_score ?? 0)}`;
  if (c.expired) return 'Expired';
  if (c.my_status === 'playing') return 'Started — finish it';
  return 'Not played yet';
}

function challengeRow(c) {
  const playable = c.my_status !== 'done' && !c.expired;
  const who = c.i_created ? 'You set this' : `${c.created_by} challenged you`;

  return el('div', { class: 'player', style: 'align-items:flex-start;gap:12px' }, [
    el('span', { style: 'flex:1;min-width:0' }, [
      el('span', { class: 'player__name', style: 'display:block', text: who }),
      el('span', {
        class: 'sidenote__meta',
        style: 'display:block',
        text: `${c.total} questions · ${c.seconds}s · ${c.played} of ${c.players} played`,
      }),
      el('span', {
        class: 'sidenote__meta',
        style: 'display:block',
        text: statusLabel(c),
      }),
    ]),
    playable
      ? el('button', {
          class: 'btn btn--primary',
          type: 'button',
          text: c.my_status === 'playing' ? 'Resume' : 'Play',
          onclick: () => play(c.challenge_id),
        })
      : el('button', {
          class: 'btn',
          type: 'button',
          text: 'Standings',
          onclick: () => showStandings(c.challenge_id),
        }),
  ]);
}

async function loadList() {
  const box = clear($('list'));
  let rows = [];
  try {
    rows = await myChallenges();
  } catch (err) {
    showError(err);
    return;
  }

  $('list-note').textContent = rows.length ? `${rows.length}` : '';

  if (!rows.length) {
    box.append(el('p', {
      class: 'sidenote__meta',
      text: 'Nothing yet. Challenge somebody and it will show up here.',
    }));
    return;
  }
  rows.forEach((c) => box.append(challengeRow(c)));
}

/* ---------- picking opponents ---------- */

function paintPicked() {
  const box = clear($('picked'));
  state.picked.forEach((name) => {
    box.append(el('button', {
      class: 'chip',
      type: 'button',
      text: `${name} ✕`,
      title: `Remove ${name}`,
      onclick: () => {
        state.picked = state.picked.filter((n) => n !== name);
        paintPicked();
      },
    }));
  });
  $('create').disabled = state.picked.length === 0;
  $('who-help').textContent = state.picked.length
    ? `${state.picked.length} of 5 chosen`
    : 'Up to five people';
}

let searchTimer = null;
function onSearchInput() {
  clearTimeout(searchTimer);
  const q = $('who').value.trim();
  const box = clear($('who-results'));
  if (q.length < 2) return;

  searchTimer = setTimeout(async () => {
    let found = [];
    try {
      found = await searchPlayers(q);
    } catch (err) {
      showError(err);
      return;
    }
    const list = clear($('who-results'));
    if (!found.length) {
      list.append(el('p', { class: 'sidenote__meta', text: 'Nobody by that name.' }));
      return;
    }
    found
      .filter((p) => !state.picked.includes(p.username))
      .forEach((p) => {
        list.append(el('button', {
          class: 'player',
          type: 'button',
          style: 'width:100%;text-align:left;border:0;cursor:pointer',
          onclick: () => {
            if (state.picked.length >= 5) {
              showError(new Error('Five is the most you can challenge at once.'));
              return;
            }
            state.picked.push(p.username);
            $('who').value = '';
            clear($('who-results'));
            paintPicked();
          },
        }, [
          el('span', {
            class: 'avatar avatar--art',
            style: 'width:26px;height:26px',
            html: avatarMarkup(p.avatar_url, p.username, 26),
          }),
          el('span', { class: 'player__name', text: p.display_name || p.username }),
        ]));
      });
  }, 220);
}

async function create() {
  if (state.busy || !state.picked.length) return;
  state.busy = true;
  $('create').disabled = true;

  try {
    await createChallenge(
      state.picked,
      null,
      Number($('ccount').value),
      Number($('csecs').value)
    );
    state.picked = [];
    $('who').value = '';
    clear($('who-results'));
    paintPicked();
    await loadList();
  } catch (err) {
    showError(err);
  } finally {
    state.busy = false;
    $('create').disabled = state.picked.length === 0;
  }
}

/* ---------- the clock ---------- */

function stopClock() {
  if (state.tick) clearInterval(state.tick);
  state.tick = null;
}

function stopAdvance() {
  if (state.advanceTimer) clearTimeout(state.advanceTimer);
  state.advanceTimer = null;
}

function tick() {
  const left = Math.max(0, state.endsAt - Date.now());
  const s = Math.ceil(left / 1000);
  $('meta').textContent = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  if (left <= 0 && !state.over) {
    stopClock();
    finish();
  }
}

/* ---------- playing ---------- */

function paintDots() {
  const box = clear($('dots'));
  state.questions.forEach((q, i) => {
    // A resumed run knows which questions are answered but not whether they
    // were right — submit told us at the time and that is gone. Those show
    // as plain filled dots rather than guessing a colour.
    const res = state.results.get(q.id);
    box.append(el('i', {
      class: res === true ? 'is-ok'
        : res === false ? 'is-no'
        : i === state.index ? 'is-now' : '',
    }));
  });
}

function renderQuestion() {
  const q = state.questions[state.index];
  if (!q) { finish(); return; }

  state.shownAt = performance.now();

  const tags = clear($('q-tags'));
  [q.category, ...(q.tags || [])].filter(Boolean).forEach((t) => {
    tags.append(el('span', { class: 'qtag', text: t }));
  });
  $('q-prompt').textContent = q.prompt;

  const opts = clear($('q-options'));
  (q.options || []).forEach((text, i) => {
    opts.append(el('button', {
      class: 'option',
      type: 'button',
      onclick: () => answer(i),
    }, [
      el('span', { class: 'option__key', text: 'ABCD'[i] }),
      el('span', { class: 'option__text', text }),
      el('span', { class: 'option__tag' }),
    ]));
  });

  paintDots();
}

/** Move to the next question I have not answered. */
function advance() {
  let i = state.index + 1;
  while (i < state.questions.length && state.answered.has(state.questions[i].id)) i += 1;
  if (i >= state.questions.length) { finish(); return; }
  state.index = i;
  renderQuestion();
}

async function answer(choice) {
  if (state.busy || state.over) return;
  const q = state.questions[state.index];
  if (!q || state.answered.has(q.id)) return;

  state.busy = true;
  const ms = Math.round(performance.now() - state.shownAt);

  let res;
  try {
    res = await submitChallengeAnswer(state.challengeId, q.id, choice, ms);
  } catch (err) {
    // The minute ending while an answer was in flight is the ordinary way a
    // run finishes, not a failure worth showing.
    if (/time is up|already/i.test(err?.message ?? '')) {
      finish();
      return;
    }
    showError(err);
    state.busy = false;
    return;
  }

  state.answered.add(q.id);
  state.results.set(q.id, Boolean(res.is_correct));
  if (res.is_correct) {
    state.correct += 1;
    state.score += res.points ?? 0;
  }
  $('score-line').textContent =
    `${fmtFullScore(state.score)} points · ${state.correct} correct`;

  [...$('q-options').children].forEach((node, n) => {
    node.disabled = true;
    node.classList.remove('option--picked');
    if (n === res.correct_index) node.classList.add('option--right');
    else if (n === choice) node.classList.add('option--wrong');
  });

  paintDots();
  state.busy = false;
  stopAdvance();
  state.advanceTimer = setTimeout(() => {
    state.advanceTimer = null;
    if (!state.over) advance();
  }, FEEDBACK_MS);
}

async function play(id) {
  let round;
  try {
    round = await startChallenge(id);
  } catch (err) {
    showError(err);
    return;
  }

  state.challengeId = id;
  state.questions = round.questions ?? [];
  state.answered = new Set(round.answered ?? []);
  state.results = new Map();
  state.index = -1;
  state.score = 0;
  state.correct = 0;
  state.over = false;

  // Trust the gap the server reports, not this machine's clock.
  const skew = round.server_now ? Date.now() - Date.parse(round.server_now) : 0;
  state.endsAt = Date.parse(round.ends_at) + skew;

  $('lobby').hidden = true;
  $('result').hidden = true;
  $('pagehead').hidden = true;
  $('run').hidden = false;
  $('score-line').textContent = '0 points · 0 correct';

  stopClock();
  tick();
  state.tick = setInterval(tick, 200);

  advance();
}

/* ---------- the end ---------- */

async function finish() {
  if (state.over) return;
  // Before the await, so the pending feedback timer cannot fire a question
  // at a run the server has already closed.
  state.over = true;
  stopClock();
  stopAdvance();

  let out;
  try {
    out = await finishChallenge(state.challengeId);
  } catch (err) {
    showError(err);
    out = null;
  }
  paintStandings(out);
}

async function showStandings(id) {
  let out = null;
  try {
    out = await challengeStandings(id);
  } catch (err) {
    showError(err);
  }
  state.over = true;
  paintStandings(out);
}

function paintStandings(s) {
  $('run').hidden = true;
  $('lobby').hidden = true;
  $('pagehead').hidden = false;
  const box = clear($('result'));
  $('result').hidden = false;

  if (!s) {
    box.append(el('p', { class: 'sidenote__meta', text: 'Could not load the standings.' }));
    box.append(backButton());
    return;
  }

  const players = s.players ?? [];
  const me = players.find((p) => p.is_me);
  const done = players.filter((p) => p.status === 'done');
  const myPlace = me && me.score != null
    ? done.filter((p) => (p.score ?? 0) > me.score).length + 1
    : null;

  const card = el('section', { class: 'card card--pad' }, [
    el('div', { class: 'card__head' }, [
      el('span', { class: 'card__title', text: 'Standings' }),
      el('span', {
        class: 'card__meta',
        text: `${done.length} of ${players.length} played`,
      }),
    ]),
  ]);

  if (me && me.score != null) {
    card.append(el('div', { class: 'state', style: 'padding:10px 0 18px' }, [
      el('div', {
        class: 'state__art',
        html: mascot(myPlace === 1 && done.length > 1 ? 'cheer' : 'happy', { size: 120 }),
      }),
      el('strong', {
        text: myPlace === 1 && done.length > 1
          ? 'You are top, for now.'
          : `${me.correct} of ${s.total} correct`,
      }),
      el('span', { text: `${fmtFullScore(me.score)} points` }),
    ]));
  }

  players.forEach((p, i) => {
    card.append(el('div', { class: 'player' + (p.is_me ? ' player--me' : '') }, [
      el('span', {
        class: 'rank__n' + (p.status === 'done' ? ` rank__n--${i + 1}` : ''),
        text: p.status === 'done' ? String(i + 1) : '–',
      }),
      el('span', {
        class: 'avatar avatar--art',
        style: 'width:28px;height:28px',
        html: avatarMarkup(p.avatar_url, p.username, 28),
      }),
      el('span', {
        class: 'player__name',
        text: p.username + (p.is_me ? ' (you)' : ''),
      }),
      el('span', {
        class: 'player__score',
        // Null means they have played and I have not, so their score is not
        // mine to see yet — or they have not played at all.
        text: p.status !== 'done' ? 'Not played'
          : p.score == null ? 'Hidden'
          : `${p.correct} · ${fmtFullScore(p.score)}`,
      }),
    ]));
  });

  if (!s.revealed) {
    card.append(el('p', {
      class: 'sidenote__meta',
      style: 'margin-top:12px',
      text: 'Scores stay hidden until you have played your own run.',
    }));
  }

  box.append(card);
  box.append(backButton());
}

function backButton() {
  return el('div', { style: 'margin-top:18px;display:flex;gap:10px;justify-content:center' }, [
    el('button', {
      class: 'btn btn--primary',
      type: 'button',
      text: 'Back to Challenges',
      onclick: async () => {
        $('result').hidden = true;
        $('lobby').hidden = false;
        state.over = false;
        await loadList();
      },
    }),
    el('a', { class: 'btn', href: 'index.html', text: 'Home' }),
  ]);
}

/* ---------- start ---------- */

async function main() {
  paintAccount();

  const session = await getSession();
  if (!session) {
    $('lobby').hidden = true;
    const box = clear($('result'));
    $('result').hidden = false;
    box.append(el('div', { class: 'state' }, [
      el('div', { class: 'state__art', html: mascot('idle', { size: 140 }) }),
      el('strong', { text: 'Sign in to challenge people' }),
      el('span', { text: 'A challenge needs an account on both sides.' }),
      el('div', { style: 'margin-top:20px' }, [
        el('button', {
          class: 'btn btn--primary',
          type: 'button',
          text: 'Sign in with Google',
          onclick: () => signInWithGoogle(),
        }),
      ]),
    ]));
    return;
  }

  $('who').addEventListener('input', onSearchInput);
  $('create').addEventListener('click', create);
  $('quit').addEventListener('click', () => {
    // Leaving does not stop the clock on the server, and should not pretend
    // to: the minute is already running. Say so by just going back.
    stopClock();
    stopAdvance();
    state.over = true;
    $('run').hidden = true;
    $('pagehead').hidden = false;
    $('lobby').hidden = false;
    loadList();
  });

  paintPicked();
  await loadList();

  // ?id=12 opens that challenge's standings straight away, so the link in a
  // message goes somewhere useful.
  const wanted = new URLSearchParams(location.search).get('id');
  if (wanted) showStandings(Number(wanted));
}

main();
