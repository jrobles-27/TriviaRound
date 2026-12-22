/* The question screen, for three modes.
 *
 *   daily   ten fixed questions, one attempt a day, progress dots, Lock In.
 *   random  endless. A question you have never answered, then another. The
 *           pill on the right counts down how much of the bank is new to you.
 *   sprint  sixty seconds. Tapping an answer commits it and the next question
 *           arrives on its own; there is no Lock In, because a confirm step
 *           in a speed round is just a tax.
 *
 * Only Sprint has a clock, and the real one is the server's: start_sprint()
 * writes attempts.ends_at and submit_answer() refuses anything later. What is
 * drawn here is a readout of that deadline, not the authority for it.
 *
 * Daily and Random have no countdown at all. Time is still measured and sent,
 * because a correct answer is worth 60 plus up to 40 that fades to nothing
 * over 30 seconds — see submit_answer(). The breakdown after each answer says
 * where the points came from, so the bonus is visible without a clock turning
 * it into a deadline.
 */

import {
  IS_DEMO, startDaily, startRandom, startSprint, nextQuestion, finishSprint,
  submitAnswer, finishAttempt, reportQuestion, getCategories, getProfile,
  updateMyProfile, guestDaily, gradeDailyQuestion, getSession, signInWithGoogle,
} from './api.js';
import { $, el, clear, mascot, scene, fmtScore } from './ui.js';

/* The question board, kept so a pre-round screen can be swapped back out. */
const BOARD_HTML = document.querySelector('.qwrap').innerHTML;

const BONUS_SECONDS = 30;
const LETTERS = ['A', 'B', 'C', 'D'];
const SPRINT_SECONDS = 60;
/** How long the right/wrong colours stay up before sprint moves on. */
const SPRINT_FEEDBACK_MS = 650;

const params = new URLSearchParams(location.search);
const asked = params.get('mode');
/** No mode at all means the chooser; `free` is the old name for random. */
const mode = ['daily', 'sprint', 'random'].includes(asked) ? asked
  : asked === 'free' ? 'random'
  : null;
/** Categories chosen for a Random run. Empty means the whole bank. */
let categories = (params.get('categories') || '').split(',').filter(Boolean);

const state = {
  attemptId: null,
  questions: [],
  index: 0,
  score: 0,
  correct: 0,
  missed: 0,
  results: [],
  picked: null,
  locked: false,
  startedAt: 0,
  unseen: null,
  endsAt: null,     // epoch ms, sprint only
  clockTick: null,
  advanceTimer: null,  // the sprint's 650ms pause on the answer marks
  personalBest: 0,
  over: false,
  /** Playing the daily round without an account. Nothing is recorded. */
  guest: false,
};

/* ---------- the bar across the top ---------- */

function setMeta(text) {
  const pill = $('meta');
  pill.textContent = text ?? '';
  pill.hidden = !text;
}

function paintDots() {
  const box = clear($('dots'));

  if (mode === 'daily') {
    const total = state.questions.length || 10;
    for (let i = 0; i < total; i += 1) {
      let cls = '';
      if (i < state.index || (i === state.index && state.locked)) {
        cls = state.results[i] === false ? 'is-no' : 'is-ok';
      } else if (i === state.index) {
        cls = 'is-now';
      }
      box.append(el('i', { class: cls }));
    }
    box.setAttribute('aria-label', `Today's round — question ${state.index + 1} of ${total}`);
    return;
  }

  // Endless modes have nothing to draw ten dots for.
  const label = mode === 'sprint'
    ? `${state.correct} correct`
    : `Question ${state.index + 1}`;
  box.append(el('span', { style: 'font-size:13px;font-weight:600;color:var(--muted)', text: label }));
  box.setAttribute('aria-label', label);
}

/* ---------- the sprint clock ---------- */

function stopClock() {
  if (state.clockTick) clearInterval(state.clockTick);
  state.clockTick = null;
}

/** The pause that leaves the answer marks up before the next question. */
function stopAdvanceTimer() {
  if (state.advanceTimer) clearTimeout(state.advanceTimer);
  state.advanceTimer = null;
}

function tickClock() {
  const left = Math.max(0, state.endsAt - Date.now());
  const s = Math.ceil(left / 1000);
  setMeta(`${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`);
  if (left <= 0 && !state.over) {
    stopClock();
    endSprint();
  }
}

function startClock(endsAtIso, serverNowIso) {
  // Trust the gap the server reports, not this machine's clock.
  const skew = serverNowIso ? Date.now() - Date.parse(serverNowIso) : 0;
  state.endsAt = Date.parse(endsAtIso) + skew;
  stopClock();
  tickClock();
  state.clockTick = setInterval(tickClock, 200);
}

/* ---------- a question ---------- */

function renderQuestion() {
  const q = state.questions[state.index];
  state.picked = null;
  state.locked = false;

  document.title = mode === 'sprint'
    ? 'Sprint — Trivia Round'
    : `Question ${state.index + 1} — Trivia Round`;

  const tags = clear($('q-tags'));
  [q.category, q.country, ...(q.tags ?? [])].filter(Boolean).forEach((t) => {
    tags.append(el('span', { class: 'qtag', text: t }));
  });

  $('q-prompt').textContent = q.prompt;
  $('q-why').hidden = true;

  const box = clear($('q-options'));
  q.options.forEach((text, i) => {
    box.append(
      el('button', { type: 'button', class: 'option', onclick: () => pick(i) }, [
        el('span', { class: 'option__key', text: LETTERS[i] }),
        el('span', { class: 'option__text', text }),
        el('span', { class: 'option__tag' }),
      ])
    );
  });

  const advance = $('advance');
  if (mode === 'sprint') {
    advance.hidden = true;
  } else {
    advance.hidden = false;
    advance.textContent = 'Lock In';
    advance.disabled = true;
    advance.onclick = () => lockIn();
  }

  paintDots();
  if (mode === 'random') setMeta(unseenLabel());
  state.startedAt = performance.now();
}

function unseenLabel() {
  if (!state.unseen) return '';
  const { unseen, live } = state.unseen;
  return unseen > 0 ? `${unseen.toLocaleString()} new` : `seen all ${live.toLocaleString()}`;
}

function pick(i) {
  if (state.locked) return;
  state.picked = i;
  [...$('q-options').children].forEach((node, n) => {
    node.classList.toggle('option--picked', n === i);
    node.setAttribute('aria-pressed', String(n === i));
  });

  // Sprint commits on the tap. Everything else waits for Lock In.
  if (mode === 'sprint') lockIn();
  else $('advance').disabled = false;
}

async function lockIn() {
  if (state.locked || state.picked === null) return;
  state.locked = true;

  const q = state.questions[state.index];
  const ms = Math.round(performance.now() - state.startedAt);
  const choice = state.picked;

  let result;
  try {
    // A guest round is graded but not stored, so it goes to a different
    // function — one that will only grade today's ten questions.
    result = state.guest
      ? await gradeDailyQuestion(q.id, choice, ms)
      : await submitAnswer(state.attemptId, q.id, choice, ms);
  } catch (err) {
    // In a sprint this is usually the deadline, which is not an error. Both
    // phrasings mean the same thing here: the minute ended while this answer
    // was in flight.
    if (mode === 'sprint'
        && /time is up|already finished/i.test(err?.message ?? '')) {
      endSprint();
      return;
    }
    console.error(err);
    state.locked = false;
    return;
  }

  [...$('q-options').children].forEach((node, n) => {
    node.disabled = true;
    node.classList.remove('option--picked');
    const tag = node.querySelector('.option__tag');
    tag.textContent = '';
    if (n === result.correct_index) {
      node.classList.add('option--right');
      if (mode !== 'sprint') tag.textContent = 'Correct';
    } else if (n === choice) {
      node.classList.add('option--wrong');
      if (mode !== 'sprint') tag.textContent = 'Your answer';
    }
  });

  state.results[state.index] = Boolean(result.is_correct);
  const points = result.points ?? 0;
  if (result.is_correct) {
    state.correct += 1;
    state.score += points;
    if (state.unseen && state.unseen.unseen > 0) state.unseen.unseen -= 1;
  } else {
    state.missed += 1;
    if (state.unseen && state.unseen.unseen > 0) state.unseen.unseen -= 1;
  }

  if (mode === 'sprint') {
    paintDots();
    // Kept on state so the end of the round can cancel it. Without that, a
    // round ending inside these 650ms let the timer fire against an attempt
    // the server had already closed.
    state.advanceTimer = setTimeout(() => {
      state.advanceTimer = null;
      if (!state.over) advanceEndless();
    }, SPRINT_FEEDBACK_MS);
    return;
  }

  if (result.explanation) {
    $('q-why-text').textContent = result.explanation;
    $('q-why').hidden = false;
  }

  // Say where the points came from, since there is no clock to infer it from.
  // 60 is the flat part; anything above it was the speed bonus.
  if (points > 0 && mode !== 'random') {
    const bonus = points - 60;
    setMeta(bonus > 0 ? `+${points} · 60 + ${bonus} speed` : `+${points}`);
  } else if (mode === 'random') {
    setMeta(points > 0 ? `+${points} · ${unseenLabel()}` : unseenLabel());
  }

  $('score-line').textContent = `${fmtScore(state.score)} points · ${state.correct} correct`;
  paintDots();

  const advance = $('advance');
  const last = mode === 'daily' && state.index === state.questions.length - 1;
  advance.textContent = last ? 'Finish Round' : 'Next Question';
  advance.disabled = false;
  advance.onclick = last ? finishDaily : advanceEndless;
}

/** Daily walks a fixed array; random and sprint ask the server for one more. */
async function advanceEndless() {
  if (state.over) return;

  if (mode === 'daily') {
    state.index += 1;
    renderQuestion();
    return;
  }

  let next;
  try {
    next = await nextQuestion(
      state.attemptId,
      mode === 'random' && categories.length ? categories : null
    );
  } catch (err) {
    console.error(err);
    closeRound(
      `<div class="state"><div class="state__art">${mascot('think', { size: 140 })}</div>`
      + '<strong>Could not fetch the next question</strong>Try again in a moment.</div>'
    );
    return;
  }

  // Either the clock ran out or the round was already closed. Both are normal
  // ends, not failures. Only a sprint has a result screen to show for it;
  // Random has no ending of its own, so it just stops.
  if (next.time_up) {
    if (mode === 'sprint') {
      endSprint();
    } else {
      closeRound(
        `<div class="state"><div class="state__art">${mascot('idle', { size: 140 })}</div>`
        + `<strong>Round over</strong>${fmtScore(state.score)} points · ${state.correct} correct`
        + `${resultButtons()}</div>`
      );
    }
    return;
  }

  state.questions.push((next.questions ?? [])[0]);
  state.index = state.questions.length - 1;
  renderQuestion();
}

/* ---------- endings ---------- */

function closeRound(html) {
  stopClock();
  stopAdvanceTimer();
  state.over = true;
  const wrap = document.querySelector('.qwrap');
  wrap.innerHTML = `<section class="qsheet">${html}</section>`;
}

/**
 * `again` is a mode that can be replayed on the spot. Sprint can: the next
 * run is a fresh minute and nothing stops you starting it. The daily cannot —
 * there is one attempt a day — and Random never ends, so it never gets here.
 * The link reloads the page rather than resetting state in place, because a
 * round carries a server-side attempt and the cheapest way to get a clean one
 * is to ask for it the same way the first did.
 */
function resultButtons(again = null) {
  const replay = again
    ? `<a class="btn btn--primary" href="play.html?mode=${again}">Play Again</a>`
    : '';
  return `<div style="margin-top:24px;display:flex;gap:10px;justify-content:center;flex-wrap:wrap">
      ${replay}
      <a class="btn${again ? '' : ' btn--primary'}" href="index.html">Home</a>
      <a class="btn" href="rankings.html">Rankings</a>
    </div>`;
}

/**
 * The ask, and only after the round. A guest has just played ten questions,
 * so there is now something to point at — which is the whole reason the round
 * did not ask first.
 */
function guestInvite() {
  return `<p style="margin:16px auto 0;max-width:42ch;font-size:14px;color:var(--muted)">
      Guest rounds are not recorded. Sign in to keep a streak, appear on the
      daily board, and play Sprint, Random and match rooms.
    </p>
    <div style="margin-top:22px;display:flex;gap:10px;justify-content:center;flex-wrap:wrap">
      <button type="button" class="btn btn--primary" id="guest-signin">Sign In with Google</button>
      <a class="btn" href="rankings.html">Rankings</a>
    </div>`;
}

/** closeRound() writes HTML, so the button it wrote is wired up after. */
function wireGuestInvite() {
  const btn = $('guest-signin');
  if (!btn) return;
  btn.addEventListener('click', () => {
    btn.disabled = true;
    btn.textContent = 'Opening Google…';
    signInWithGoogle().catch((err) => {
      console.error(err);
      btn.disabled = false;
      btn.textContent = 'Sign In with Google';
    });
  });
}

async function finishDaily() {
  // A guest has no attempt to close — there was never a row.
  if (!state.guest) {
    try {
      await finishAttempt(state.attemptId);
    } catch (err) {
      console.error(err);
    }
  }

  const total = state.questions.length;
  const pct = total ? Math.round((state.correct / total) * 100) : 0;
  const mood = pct >= 70 ? 'cheer' : pct >= 40 ? 'idle' : 'sad';

  closeRound(`
    <div class="state">
      <div class="state__art">${mascot(mood, { size: 140 })}</div>
      <strong>${fmtScore(state.score)} Points</strong>
      ${state.correct} of ${total} correct · ${pct}% accuracy
      ${state.guest ? guestInvite() : resultButtons()}
    </div>`);

  if (state.guest) wireGuestInvite();

  document.title = 'Round complete — Trivia Round';
  setMeta(null);
}

async function endSprint() {
  if (state.over) return;
  // Set before the await, not after it. finish_sprint() is a round trip, and
  // until it came back the round was over in fact but not in state — which is
  // the window the pending next-question timer used to slip through, landing
  // on an attempt the server had just closed.
  state.over = true;
  stopClock();
  stopAdvanceTimer();

  let out;
  try {
    out = await finishSprint(state.attemptId);
  } catch (err) {
    console.error(err);
    out = { correct: state.correct, answered: state.correct + state.missed,
            personal_best: state.personalBest, is_record: false };
  }

  const mood = out.is_record ? 'cheer' : out.correct >= 8 ? 'happy' : 'idle';

  closeRound(`
    <div class="state">
      <div class="state__art">${mascot(mood, { size: 140 })}</div>
      <strong>${out.correct} correct in a minute</strong>
      ${out.answered} answered${out.is_record ? '' : ` · your best is ${out.personal_best}`}
      ${out.is_record
        ? '<p style="margin:12px 0 0;font-size:15px;font-weight:650;color:var(--green)">'
          + 'A new personal record.</p>'
        : ''}
      ${resultButtons('sprint')}
    </div>`);

  document.title = 'Sprint over — Trivia Round';
  setMeta(null);
}

/** The daily is one attempt a day, which start_daily() already enforces. */
function showSpentDaily(round) {
  const total = (round.questions ?? []).length || 10;

  closeRound(`
    <div class="state">
      <div class="state__art">${mascot('happy', { size: 140 })}</div>
      <strong>${fmtScore(round.score ?? 0)} Points</strong>
      ${round.correct ?? 0} of ${total} correct today${
        round.correct != null
          ? ` · ${Math.round((round.correct / Math.max(1, total)) * 100)}% accuracy`
          : ''
      }
      <p style="margin:14px 0 0;font-size:14px;color:var(--muted)">
        Everyone gets the same ten, once. The next round opens at midnight in Manila.
      </p>
      <div style="margin-top:24px;display:flex;gap:10px;justify-content:center;flex-wrap:wrap">
        <a class="btn btn--primary" href="play.html?mode=random">Play Random</a>
        <a class="btn" href="rankings.html">Rankings</a>
      </div>
    </div>`);

  document.title = "Today's round is done — Trivia Round";
}

/* ---------- the screens before a round ---------- */

/** Swap the question board out for a full-width panel. */
function screen(nodes) {
  const wrap = document.querySelector('.qwrap');
  clear(wrap);
  const sheet = el('section', { class: 'qsheet' });
  // Skipping nullish entries is how el() treats its children, and callers
  // write `condition ? el(...) : null` expecting the same here. append(null)
  // does not throw — it writes the text "null" into the page, which is how
  // the mode chooser came to have a stray "null" under Sprint.
  [].concat(nodes).forEach((n) => { if (n != null) sheet.append(n); });
  wrap.append(sheet);
  setMeta(null);
  clear($('dots'));
}

/** Put the question board back, ready to render into. */
function restoreBoard() {
  const wrap = document.querySelector('.qwrap');
  wrap.innerHTML = BOARD_HTML;
  state.over = false;
  initReport();
}

const modeCard = (href, name, blurb) =>
  el('a', { class: 'option', href, style: 'text-decoration:none' }, [
    el('span', {}, [
      el('span', { class: 'mode__name', text: name }),
      el('span', { class: 'mode__meta', text: blurb }),
    ]),
  ]);

/** No mode in the URL: ask which. */
function chooseMode(signedIn) {
  document.title = 'Play — Trivia Round';
  screen([
    el('p', { class: 'qprompt', style: 'margin-bottom:18px', text: 'What are you playing?' }),
    el('div', { class: 'options' }, [
      modeCard('play.html?mode=daily', 'Daily',
        signedIn
          ? 'Ten questions, the same ten for everyone, once a day'
          : 'Ten questions, the same ten for everyone. No account needed'),
      modeCard('play.html?mode=random', 'Random',
        'Endless, no clock. Questions you have never seen first'),
      modeCard('play.html?mode=sprint', 'Sprint',
        'Sixty seconds. As many as you can'),
    ]),
    // Said once, here, rather than letting someone pick a mode and meet a
    // sign-in wall on the other side of the tap.
    signedIn ? null : el('p', {
      style: 'margin:16px 0 0;font-size:14px;color:var(--muted)',
      text: 'Random and Sprint need an account — they count towards your record.',
    }),
  ]);
}

/** Sprint: nobody should be mid-blink when a one-minute clock starts. */
async function sprintIntro() {
  document.title = 'Sprint — Trivia Round';

  const best = await getProfile().then((p) => p?.sprint_best ?? 0).catch(() => 0);

  const start = el('button', {
    type: 'button', class: 'btn btn--primary btn--lg btn--block', text: 'Start Sprint',
  });
  start.addEventListener('click', () => { start.disabled = true; beginRound(); });

  screen([
    el('p', { class: 'qprompt', text: 'Sixty seconds' }),
    el('p', { class: 'why__text', style: 'margin:10px 0 0' },
      ['Answer as many as you can. Tapping an option commits it straight away — '
       + 'there is no Lock In — and the next question follows on its own. '
       + 'Your record counts correct answers, so guessing fast will not beat knowing.']),
    el('p', { style: 'margin:18px 0 22px;font-size:15px;font-weight:650' },
      [best ? `Your record: ${best} correct` : 'No record yet. Set one.']),
    start,
  ]);
}

/** Random: pick categories first, with favourites remembered on the profile. */
async function randomSetup() {
  document.title = 'Random — Trivia Round';

  const [allCats, profile] = await Promise.all([
    getCategories().catch(() => []),
    getProfile().catch(() => null),
  ]);

  // A category with nothing live in it is a dead end here: picking only that
  // one leaves start_random() with no questions to hand back. A new category
  // shows up the moment it has its first live question.
  const cats = allCats.filter((c) => (c.question_count ?? 0) > 0);

  const favourites = profile?.favorite_categories ?? [];
  // A link that named categories wins; otherwise start from saved favourites.
  let chosen = new Set(categories.length ? categories : favourites);

  const grid = el('div', { class: 'cat-grid', style: 'margin-bottom:16px' });
  const note = el('span', { class: 'card__meta' });

  const refresh = () => {
    note.textContent = chosen.size === 0
      ? `Everything — ${cats.length} categories`
      : `${chosen.size} of ${cats.length} selected`;
    [...grid.children].forEach((node) => {
      const on = chosen.has(node.dataset.slug);
      node.classList.toggle('chip--on', on);
      node.setAttribute('aria-pressed', String(on));
    });
  };

  cats.forEach((c) => {
    const tick = el('button', {
      type: 'button', class: 'chip', 'data-slug': c.slug, 'aria-pressed': 'false',
      onclick: () => {
        if (chosen.has(c.slug)) chosen.delete(c.slug);
        else chosen.add(c.slug);
        refresh();
      },
    }, [
      el('span', { class: 'chip__dot' }),
      c.name,
      el('span', { class: 'chip__count', text: String(c.question_count ?? '') }),
    ]);
    grid.append(tick);
  });

  const all = el('button', { type: 'button', class: 'btn btn--quiet', text: 'Select all' });
  all.addEventListener('click', () => {
    chosen = chosen.size === cats.length ? new Set() : new Set(cats.map((c) => c.slug));
    refresh();
  });

  const save = el('button', { type: 'button', class: 'btn btn--quiet', text: 'Save as my favourites' });
  save.addEventListener('click', async () => {
    save.disabled = true;
    save.textContent = 'Saving…';
    try {
      await updateMyProfile({ favorite_categories: [...chosen] });
      save.textContent = 'Saved as favourites';
    } catch (err) {
      console.error(err);
      save.textContent = 'Could not save';
    }
  });

  const start = el('button', {
    type: 'button', class: 'btn btn--primary btn--lg btn--block', text: 'Start Random',
  });
  start.addEventListener('click', () => {
    categories = [...chosen];
    start.disabled = true;
    beginRound();
  });

  screen([
    el('p', { class: 'qprompt', style: 'margin-bottom:6px', text: 'Random' }),
    el('p', { class: 'why__text', style: 'margin:0 0 16px' },
      ['Endless, and no clock. You get questions you have never answered before; '
       + 'once the bank runs out it comes round again, oldest first.']),
    el('div', { class: 'card__head' }, [
      el('span', { class: 'card__title', text: 'Categories' }), note,
    ]),
    grid,
    el('div', { style: 'display:flex;gap:14px;flex-wrap:wrap;margin-bottom:18px' }, [all, save]),
    start,
  ]);

  refresh();
}

/* ---------- report ---------- */

function initReport() {
  // Reporting a question writes a row against a player, so there is nothing a
  // guest can do with the button but meet an error. restoreBoard() rebuilds
  // the board from scratch and calls this again, which is why the hiding
  // lives here rather than in main().
  if (state.guest) { $('report-btn').hidden = true; return; }

  $('report-btn').addEventListener('click', () => {
    if ($('report-box')) return;

    const send = el('button', { type: 'button', class: 'btn btn--quiet', text: 'Send' });
    const reason = el('select', { class: 'input', id: 'report-reason', style: 'width:auto;padding:7px 10px;font-size:13px' }, [
      el('option', { value: 'wrong_answer', text: 'Wrong answer' }),
      el('option', { value: 'ambiguous', text: 'Ambiguous' }),
      el('option', { value: 'typo', text: 'Typo' }),
      el('option', { value: 'offensive', text: 'Offensive' }),
      el('option', { value: 'duplicate', text: 'Duplicate' }),
      el('option', { value: 'other', text: 'Other' }),
    ]);

    const box = el('span', {
      id: 'report-box',
      style: 'display:flex;gap:8px;align-items:center;flex-wrap:wrap',
    }, [
      el('label', { class: 'visually-hidden', for: 'report-reason', text: 'Reason' }),
      reason,
      send,
    ]);

    $('report-btn').replaceWith(box);

    send.addEventListener('click', async () => {
      try {
        await reportQuestion(state.questions[state.index].id, reason.value, null);
        box.replaceWith(el('span', {
          style: 'font-size:13px;color:var(--muted)',
          text: 'Reported. Thank you.',
        }));
      } catch (err) {
        console.error(err);
      }
    });
  });
}

/* ---------- boot ---------- */

/** Actually start the chosen mode and hand over to the question board. */
async function beginRound() {
  restoreBoard();

  let round;
  try {
    if (mode === 'daily') round = state.guest ? await guestDaily() : await startDaily();
    else if (mode === 'sprint') round = await startSprint(SPRINT_SECONDS);
    else round = await startRandom(categories.length ? categories : null);
  } catch (err) {
    console.error(err);

    // 28000 is the signed-out case. Telling someone to "try again in a
    // moment" when they need an account is useless.
    const needsAccount = err?.code === '28000' || /sign in/i.test(err?.message ?? '');

    closeRound(needsAccount
      ? `<div class="state"><div class="state__art">${mascot('idle', { size: 140 })}</div>`
        + '<strong>Sign in to play</strong>'
        + 'Rounds are tied to an account so your streak and score are kept.'
        + '<div style="margin-top:24px"><a class="btn btn--primary" href="index.html">'
        + 'Back to Home</a></div></div>'
      : `<div class="state"><div class="state__art">${mascot('think', { size: 140 })}</div>`
        + `<strong>Could not start the round</strong>${
          IS_DEMO ? 'Add your Supabase keys in assets/js/config.js.' : 'Try again in a moment.'
        }</div>`);
    return;
  }

  state.attemptId = round.attempt_id;
  state.questions = round.questions ?? [];
  state.unseen = round.seen ?? null;
  state.personalBest = round.personal_best ?? 0;

  if (!state.questions.length) {
    closeRound(
      `<div class="state"><div class="state__art">${scene('no-questions', 180)}</div>`
      + '<strong>No questions yet</strong>Add some in the admin panel.</div>'
    );
    return;
  }

  if (mode === 'daily') {
    if (round.finished) {
      showSpentDaily(round);
      return;
    }
    // Part-way through: pick up at the first unanswered question rather than
    // starting over. Answers go in order, so the count is the index.
    const answered = Math.min(round.answered ?? 0, state.questions.length - 1);
    state.index = answered;
    state.score = round.score ?? 0;
    state.results = new Array(answered).fill(true);
    if (answered > 0) {
      $('score-line').textContent = `${fmtScore(state.score)} points · resumed at ${answered + 1}`;
    } else if (state.guest) {
      // Said before the first question rather than sprung at the end.
      $('score-line').textContent = 'Playing as a guest — this round is not recorded';
    }
  }

  if (mode === 'sprint') {
    $('score-line').textContent = state.personalBest
      ? `Personal record: ${state.personalBest}`
      : 'No record yet — set one';
    startClock(round.ends_at, round.server_now);
  }

  renderQuestion();
}

async function main() {
  const signedIn = Boolean(await getSession().catch(() => null));
  // The daily round is open to anyone. The other two are tied to a record, so
  // they are not, and start_random()/start_sprint() say so themselves.
  state.guest = !signedIn && mode === 'daily';

  initReport();

  if (mode === null) { chooseMode(signedIn); return; }

  // Daily goes straight in — it is ten questions with no clock and no setup.
  // The other two get a screen first: Sprint because a minute should not
  // start while you are still reading, Random because the categories are
  // worth choosing before the first question arrives.
  if (mode === 'daily') { await beginRound(); return; }

  try {
    if (mode === 'sprint') await sprintIntro();
    else await randomSetup();
  } catch (err) {
    console.error(err);
    const needsAccount = err?.code === '28000' || /sign in/i.test(err?.message ?? '');
    closeRound(needsAccount
      ? `<div class="state"><div class="state__art">${mascot('idle', { size: 140 })}</div>`
        + '<strong>Sign in to play</strong>'
        + 'Rounds are tied to an account so your streak and score are kept.'
        + '<div style="margin-top:24px"><a class="btn btn--primary" href="index.html">'
        + 'Back to Home</a></div></div>'
      : `<div class="state"><div class="state__art">${mascot('think', { size: 140 })}</div>`
        + '<strong>Could not set up the round</strong>Try again in a moment.</div>');
  }
}

main();
