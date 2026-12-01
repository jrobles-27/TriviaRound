/* The question screen: one sheet, four answers, a row of dots.

   There is no countdown. Nothing ends a question but answering it. Time is
   still measured and sent, because the speed bonus is worth up to 40 points
   over the first 30 seconds and nothing after — see submit_answer(). A clock
   on screen made that a deadline; without one it is just a reward for knowing
   the answer, and the breakdown after locking in says where the points came
   from. */

import {
  IS_DEMO, startDaily, startFreePlay, submitAnswer, finishAttempt, reportQuestion,
} from './api.js';
import { $, el, clear, mascot, scene } from './ui.js';

/** The window the speed bonus decays over, matching submit_answer(). */
const BONUS_SECONDS = 30;
const LETTERS = ['A', 'B', 'C', 'D'];

const params = new URLSearchParams(location.search);
const mode = params.get('mode') === 'daily' ? 'daily' : 'free';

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
};

/* ---------- progress dots ---------- */

function paintDots() {
  const box = clear($('dots'));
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

  const label = mode === 'daily' ? "Today's round" : 'Free play';
  box.setAttribute('aria-label', `${label} — question ${state.index + 1} of ${total}`);
}

/* ---------- a question ---------- */

function renderQuestion() {
  const q = state.questions[state.index];
  state.picked = null;
  state.locked = false;

  document.title = `Question ${state.index + 1} — Trivia Round`;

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
  advance.textContent = 'Lock In';
  advance.disabled = true;
  advance.onclick = () => lockIn(false);

  paintDots();
  state.startedAt = performance.now();
}

function pick(i) {
  if (state.locked) return;
  state.picked = i;
  [...$('q-options').children].forEach((node, n) => {
    node.classList.toggle('option--picked', n === i);
    node.setAttribute('aria-pressed', String(n === i));
  });
  $('advance').disabled = false;
}

async function lockIn() {
  if (state.locked || state.picked === null) return;
  state.locked = true;

  const q = state.questions[state.index];
  const ms = Math.round(performance.now() - state.startedAt);
  const choice = state.picked;

  let result;
  try {
    result = await submitAnswer(state.attemptId, q.id, choice, ms);
  } catch (err) {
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
      tag.textContent = 'Correct';
    } else if (n === choice) {
      node.classList.add('option--wrong');
      tag.textContent = 'Your answer';
    }
  });

  if (result.explanation) {
    $('q-why-text').textContent = result.explanation;
    $('q-why').hidden = false;
  }

  state.results[state.index] = Boolean(result.is_correct);
  const points = result.points ?? 0;
  if (result.is_correct) {
    state.correct += 1;
    state.score += points;
  } else {
    state.missed += 1;
  }

  // Say where the points came from, since there is no clock to infer it from.
  // 60 is the flat part; anything above it was the speed bonus.
  const gained = $('gained');
  if (points > 0) {
    const bonus = points - 60;
    gained.textContent = bonus > 0 ? `+${points}  ·  60 + ${bonus} speed` : `+${points}`;
    gained.title = `Answered in ${(ms / 1000).toFixed(1)}s. The bonus fades to nothing over `
                 + `${BONUS_SECONDS} seconds.`;
  } else {
    gained.textContent = '';
  }
  gained.hidden = points <= 0;

  $('score-line').textContent = `${state.score} points · ${state.correct} correct`;
  paintDots();

  const advance = $('advance');
  const last = state.index === state.questions.length - 1;
  advance.textContent = last ? 'Finish Round' : 'Next Question';
  advance.disabled = false;
  advance.onclick = last ? finish : next;
}

function next() {
  state.index += 1;
  $('gained').hidden = true;
  renderQuestion();
}

/* ---------- the end of a round ---------- */

/** Replaces the question, the answers and the footer with one result sheet. */
function closeRound(html) {
  const wrap = document.querySelector('.qwrap');
  wrap.innerHTML = `<section class="qsheet">${html}</section>`;
}

async function finish() {
  try {
    await finishAttempt(state.attemptId);
  } catch (err) {
    console.error(err);
  }

  const total = state.questions.length;
  const pct = total ? Math.round((state.correct / total) * 100) : 0;
  const mood = pct >= 70 ? 'cheer' : pct >= 40 ? 'idle' : 'sad';

  closeRound(`
    <div class="state">
      <div class="state__art">${mascot(mood, { size: 140 })}</div>
      <strong>${state.score} Points</strong>
      ${state.correct} of ${total} correct · ${pct}% accuracy
      <div style="margin-top:24px;display:flex;gap:10px;justify-content:center;flex-wrap:wrap">
        <a class="btn btn--primary" href="index.html">Home</a>
        <a class="btn" href="rankings.html">Rankings</a>
      </div>
    </div>`);

  document.title = 'Round complete — Trivia Round';
}

/* ---------- report ---------- */

function initReport() {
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

/**
 * The daily is one attempt a day, which the database already enforces —
 * start_daily() hands back the attempt you already have. This is the screen
 * for that, instead of silently replaying a round you cannot score again.
 *
 * It shows the score and how many you answered, which is all start_daily()
 * returns. A per-question review needs an RPC that can send correct_index for
 * your own finished attempt; there isn't one yet.
 */
function showSpentDaily(round) {
  const total = (round.questions ?? []).length || 10;

  closeRound(`
    <div class="state">
      <div class="state__art">${mascot('happy', { size: 140 })}</div>
      <strong>${round.score ?? 0} Points</strong>
      You answered ${round.answered ?? total} of ${total} today
      <p style="margin:14px 0 0;font-size:14px;color:var(--muted)">
        Everyone gets the same ten, once. The next round opens at midnight in Manila.
      </p>
      <div style="margin-top:24px;display:flex;gap:10px;justify-content:center;flex-wrap:wrap">
        <a class="btn btn--primary" href="play.html?mode=free">Keep Playing</a>
        <a class="btn" href="rankings.html">Rankings</a>
      </div>
    </div>`);

  document.title = "Today's round is done — Trivia Round";
}

async function main() {
  initReport();

  let round;
  try {
    round = mode === 'daily'
      ? await startDaily()
      : await startFreePlay(params.get('category'), 10);
  } catch (err) {
    console.error(err);

    // 28000 is the signed-out case from start_daily / start_free_play. Telling
    // someone to "try again in a moment" when they need an account is useless.
    const needsAccount = err?.code === '28000' || /sign in/i.test(err?.message ?? '');

    if (needsAccount) {
      closeRound(
        `<div class="state"><div class="state__art">${mascot('idle', { size: 140 })}</div>`
        + '<strong>Sign in to play</strong>'
        + 'Rounds are tied to an account so your streak and score are kept.'
        + '<div style="margin-top:24px"><a class="btn btn--primary" href="index.html">'
        + 'Back to Home</a></div></div>'
      );
    } else {
      closeRound(
        `<div class="state"><div class="state__art">${mascot('think', { size: 140 })}</div>`
        + `<strong>Could not start the round</strong>${
          IS_DEMO ? 'Add your Supabase keys in assets/js/config.js.' : 'Try again in a moment.'
        }</div>`
      );
    }
    return;
  }

  state.attemptId = round.attempt_id;
  state.questions = round.questions ?? [];

  if (!state.questions.length) {
    closeRound(
      `<div class="state"><div class="state__art">${scene('no-questions', 180)}</div>`
      + '<strong>No questions yet</strong>Add some in the admin panel.</div>'
    );
    return;
  }

  if (mode === 'daily' && round.finished) {
    showSpentDaily(round);
    return;
  }

  // Part-way through: pick up at the first unanswered question rather than
  // starting over. Answers go in order, so the count is the index.
  const answered = Math.min(round.answered ?? 0, state.questions.length - 1);
  state.index = answered;
  state.score = round.score ?? 0;
  state.correct = 0;
  state.results = new Array(answered).fill(true);
  if (answered > 0) {
    $('score-line').textContent = `${state.score} points · resumed at ${answered + 1}`;
  }

  renderQuestion();
}

main();
