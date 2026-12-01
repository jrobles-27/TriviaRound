/* Public numbers for the whole site. No sign-in needed — site_stats() is
   granted to anon, and nothing in it is personal. */

import { IS_DEMO, siteStats } from './api.js';
import { $, el, clear, paintAccount, showError } from './ui.js';

const num = (n) => (n == null ? '—' : Number(n).toLocaleString());

/** A bar instead of a second number: 40 easy questions reads as a shape. */
function difficultyBar(accuracy) {
  if (accuracy == null) {
    return el('span', { class: 'card__meta', text: 'not played yet' });
  }
  const pct = Math.max(2, Math.min(100, accuracy));
  // Green where people do well, red where they struggle.
  const hue = accuracy >= 75 ? 'var(--green)' : accuracy >= 55 ? 'var(--blue)' : 'var(--orange)';
  return el('span', {
    style: 'display:flex;align-items:center;gap:8px;min-width:120px',
  }, [
    el('span', {
      style: 'flex:1;height:6px;border-radius:999px;background:var(--fill-2);overflow:hidden',
    }, [
      el('span', { style: `display:block;height:100%;width:${pct}%;background:${hue}` }),
    ]),
  ]);
}

function paint(s) {
  $('s-questions').textContent = num(s.questions);
  $('s-players').textContent = num(s.players);
  $('s-categories').textContent = num(s.categories);
  $('s-countries').textContent = num(s.countries);
  $('s-rounds').textContent = num(s.rounds_played);
  $('s-accuracy').textContent = s.accuracy == null ? '—' : `${Math.round(s.accuracy)}%`;

  const cats = s.by_category ?? [];
  const rows = clear($('cat-rows'));

  cats.forEach((c) => {
    rows.append(el('tr', {}, [
      el('td', { text: c.name }),
      el('td', { class: 'num', text: num(c.questions) }),
      el('td', { class: 'num', text: num(c.answered) }),
      el('td', { class: 'num', text: c.accuracy == null ? '—' : `${c.accuracy}%` }),
      el('td', {}, [difficultyBar(c.accuracy)]),
    ]));
  });

  const played = cats.filter((c) => c.accuracy != null);
  if (played.length >= 2) {
    const sorted = [...played].sort((a, b) => a.accuracy - b.accuracy);
    const hardest = sorted[0];
    const easiest = sorted[sorted.length - 1];
    $('cat-foot').textContent =
      `Hardest so far: ${hardest.name} at ${hardest.accuracy}%. `
      + `Easiest: ${easiest.name} at ${easiest.accuracy}%. `
      + `${num(s.answers)} answers across ${num(s.daily_rounds)} daily rounds.`;
  } else {
    $('cat-foot').textContent =
      `${num(s.answers)} answers so far — the difficulty column fills in as people play.`;
  }
}

async function main() {
  await paintAccount();

  if (IS_DEMO) {
    $('cat-foot').textContent = 'Supabase is not connected, so there are no numbers to show.';
    return;
  }

  try {
    paint(await siteStats());
  } catch (err) {
    showError(err);
  }
}

main();
