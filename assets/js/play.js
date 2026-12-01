/* The question screen: one sheet, four answers, a clock and a row of dots. */

import {
  IS_DEMO, startDaily, startFreePlay, submitAnswer, finishAttempt, reportQuestion,
} from './api.js';
import { $, el, clear, mascot, scene } from './ui.js';

const SECONDS = 30;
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
  ticker: null,
};

/* ---------- clock ---------- */

function stopTimer() {
  if (state.ticker) clearInterval(state.ticker);
  state.ticker = null;
}

function showClock(seconds) {
  const s = Math.max(0, Math.ceil(seconds));
  $('clock').textContent = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}

function tick() {
  const left = Math.max(0, SECONDS - (performance.now() - state.startedAt) / 1000);
  showClock(left);
  if (left <= 0 && !state.locked) {
    stopTimer();
    lockIn(true);
  }
}

function startTimer() {
  stopTimer();
  state.startedAt = performance.now();
  tick();
  state.ticker = setInterval(tick, 200);
}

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
  startTimer();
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

async function lockIn(timedOut) {
  if (state.locked) return;
  state.locked = true;
  stopTimer();

  const q = state.questions[state.index];
  const ms = Math.round(performance.now() - state.startedAt);
  const choice = timedOut ? null : state.picked;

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
  if (result.is_correct) {
    state.correct += 1;
    state.score += result.points ?? 0;
  } else {
    state.missed += 1;
  }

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
  renderQuestion();
}

/* ---------- the end of a round ---------- */

/** Replaces the question, the answers and the footer with one result sheet. */
function closeRound(html) {
  stopTimer();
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
  $('clock').hidden = true;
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

async function main() {
  initReport();
  showClock(SECONDS);

  let round;
  try {
    round = mode === 'daily'
      ? await startDaily()
      : await startFreePlay(params.get('category'), 10);
  } catch (err) {
    console.error(err);
    closeRound(
      `<div class="state"><div class="state__art">${mascot('think', { size: 140 })}</div>`
      + `<strong>Could not start the round</strong>${
        IS_DEMO ? 'Add your Supabase keys in assets/js/config.js.' : 'Try again in a moment.'
      }</div>`
    );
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

  renderQuestion();
}

main();
