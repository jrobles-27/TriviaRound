/* The landing page: date, title, Play Now, two figures, today's board. */

import { IS_DEMO, getMyStats, getDailyLeaderboard, onAuthChange } from './api.js';
import { $, el, clear, paintAccount, fmtScore } from './ui.js';

/* ---------- date and reset ---------- */

function paintDate() {
  const now = new Date();
  $('today-date').textContent = now.toLocaleDateString(undefined, {
    day: 'numeric', month: 'long',
  });

  // Daily resets at midnight Manila time (UTC+8), shown in the visitor's own clock.
  const nextReset = new Date(Date.UTC(
    now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate(), 16, 0, 0
  ));
  if (nextReset <= now) nextReset.setUTCDate(nextReset.getUTCDate() + 1);
  const mins = Math.round((nextReset - now) / 60000);
  $('reset-line').textContent = `resets in ${Math.floor(mins / 60)}h ${mins % 60}m`;
}

/* ---------- figures ---------- */

const REDUCED = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

/** Counts a figure up from zero, unless the visitor asked for less motion. */
function countUp(node, target, suffix = '', duration = 700) {
  if (!node) return;
  if (REDUCED || !Number.isFinite(target)) {
    node.textContent = `${Number.isFinite(target) ? target.toLocaleString() : target}${suffix}`;
    return;
  }
  const started = performance.now();
  const step = (now) => {
    const t = Math.min(1, (now - started) / duration);
    node.textContent = `${Math.round(target * (1 - (1 - t) ** 3)).toLocaleString()}${suffix}`;
    if (t < 1) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}

function paintStats(s) {
  if (s.accuracy == null) $('stat-accuracy').textContent = '—';
  else countUp($('stat-accuracy'), Math.round(s.accuracy), '%');

  countUp($('stat-answered'), s.answered ?? 0);

  const streak = s.streak ?? 0;
  $('streak-line').textContent = `${streak} day streak`;
}

/* ---------- today's board ---------- */

function paintRanks(rows) {
  const ol = clear($('ranks'));

  if (!rows.length) {
    ol.append(el('li', { style: 'color:var(--muted);font-size:13.5px' }, ['No scores yet today.']));
    return;
  }

  rows.slice(0, 3).forEach((r, i) => {
    ol.append(
      el('li', {}, [
        el('span', { class: `rank__n rank__n--${i + 1}`, text: String(i + 1) }),
        el('span', { class: 'rank__name', text: r.username }),
        el('span', { class: 'rank__score', text: fmtScore(r.score) }),
      ])
    );
  });
}

/* ---------- boot ---------- */

async function main() {
  if (IS_DEMO) $('setup-banner').hidden = false;

  paintDate();
  setInterval(paintDate, 60000);

  await paintAccount();
  onAuthChange(() => paintAccount()).catch(() => {});

  const [stats, ranks] = await Promise.allSettled([getMyStats(), getDailyLeaderboard(3)]);

  if (stats.status === 'fulfilled') paintStats(stats.value);
  if (ranks.status === 'fulfilled') paintRanks(ranks.value);

  [stats, ranks].forEach((r) => {
    if (r.status === 'rejected') console.error(r.reason);
  });
}

main();
