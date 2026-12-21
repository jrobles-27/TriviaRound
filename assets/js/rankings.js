/* Five boards, because the modes are not comparable.
 *
 *   Daily (today)     score on today's ten, same questions for everyone
 *   Daily (all time)  those scores added up
 *   Random            points accumulated, since the mode never ends
 *   Sprint            personal record, the most correct in one minute
 *   Matches           matches won, counting only rooms of four or more
 *
 * One combined table would rank a player who grinds Random above someone who
 * is better at the game, so each mode keeps its own measure. */

import {
  IS_DEMO, getDailyLeaderboard, dailyAllTime, randomLeaderboard, sprintLeaderboard,
  matchesLeaderboard, myRank, getSession,
} from './api.js';
import { $, el, clear, paintAccount, showState, showError, avatarMarkup, fmtScore } from './ui.js';

const BOARDS = [
  { id: 'daily', label: 'Daily' },
  { id: 'alltime', label: 'Daily · All Time' },
  { id: 'random', label: 'Random' },
  { id: 'sprint', label: 'Sprint' },
  { id: 'matches', label: 'Matches' },
];

let view = 'daily';

/** Avatar plus name, for a table cell. */
const player = (row) =>
  el('span', { style: 'display:flex;align-items:center;gap:10px' }, [
    el('span', {
      class: 'avatar avatar--art',
      style: 'width:28px;height:28px;flex:none',
      html: avatarMarkup(row.avatar_url, row.username, 28),
    }),
    el('span', { text: row.display_name || row.username }),
  ]);

function table(headers, rows) {
  const wrap = el('div', { class: 'tablewrap' });
  const t = el('table', { class: 'table' });
  const tr = el('tr');
  headers.forEach((h) => tr.append(el('th', { class: h.num ? 'num' : null, text: h.text ?? h })));
  const tbody = el('tbody');
  rows.forEach((cells) => {
    const r = el('tr');
    cells.forEach((c) => {
      if (c instanceof Node) {
        const td = el('td');
        td.append(c);
        r.append(td);
        return;
      }
      r.append(el('td', { class: c && c.num ? 'num' : null, text: c && c.num ? c.num : c ?? '—' }));
    });
    tbody.append(r);
  });
  t.append(el('thead', {}, [tr]), tbody);
  wrap.append(t);
  return wrap;
}

function head(board, title, meta) {
  board.append(el('div', { class: 'card__head' }, [
    el('span', { class: 'card__title', text: title }),
    el('span', { class: 'card__meta', text: meta }),
  ]));
}

const empty = (board, title, detail) =>
  showState(board, title, detail, { href: 'play.html', label: 'Play' }, 'empty-board');

async function paintDaily() {
  const rows = await getDailyLeaderboard(50);
  const board = clear($('board'));
  head(board, "Today's round", `${rows.length} finished`);
  if (!rows.length) {
    empty(board, 'No scores yet today', 'Be the first to finish the round.');
    return;
  }
  board.append(table(
    ['#', 'Player', { text: 'Correct', num: true }, { text: 'Score', num: true }],
    rows.map((r, i) => [
      { num: String(i + 1) }, player(r),
      { num: `${r.correct_count}/10` }, { num: fmtScore(r.score) },
    ])
  ));
}

async function paintAllTime() {
  const rows = await dailyAllTime(50);
  const board = clear($('board'));
  head(board, 'Daily, all time', 'Every finished daily round added up');
  if (!rows.length) {
    empty(board, 'No finished rounds yet', 'This board fills up as people play.');
    return;
  }
  board.append(table(
    ['#', 'Player', { text: 'Rounds', num: true }, { text: 'Correct', num: true },
      { text: 'Total', num: true }],
    rows.map((r, i) => [
      { num: String(i + 1) }, player(r),
      { num: String(r.rounds) }, { num: String(r.correct) }, { num: fmtScore(r.score) },
    ])
  ));
}

async function paintRandom() {
  const rows = await randomLeaderboard(50);
  const board = clear($('board'));
  head(board, 'Random', 'Points accumulated — the mode never ends');
  if (!rows.length) {
    empty(board, 'Nobody has played Random yet', 'Points add up for as long as you keep going.');
    return;
  }
  board.append(table(
    ['#', 'Player', { text: 'Answered', num: true }, { text: 'Accuracy', num: true },
      { text: 'Points', num: true }],
    rows.map((r, i) => [
      { num: String(i + 1) }, player(r),
      { num: String(r.answered) },
      { num: r.accuracy == null ? '—' : `${r.accuracy}%` },
      { num: fmtScore(r.score) },
    ])
  ));
}

async function paintSprint() {
  const rows = await sprintLeaderboard(50);
  const board = clear($('board'));
  head(board, 'Sprint', 'Most correct answers in one minute');
  if (!rows.length) {
    empty(board, 'No records yet', 'Sixty seconds, as many as you can.');
    return;
  }
  board.append(table(
    ['#', 'Player', { text: 'Record', num: true }],
    rows.map((r, i) => [{ num: String(i + 1) }, player(r), { num: String(r.best) }])
  ));
}

async function paintMatches() {
  const rows = await matchesLeaderboard(50);
  const board = clear($('board'));
  head(board, 'Matches won', 'Rooms of four or more players');
  if (!rows.length) {
    empty(board, 'No matches won yet',
      'A win counts once four or more people play the room out.');
    return;
  }
  board.append(table(
    ['#', 'Player', { text: 'Won', num: true }, { text: 'Played', num: true },
      { text: 'Win rate', num: true }],
    rows.map((r, i) => [
      { num: String(i + 1) }, player(r),
      { num: String(r.wins) }, { num: String(r.played) },
      { num: r.win_rate == null ? '—' : `${r.win_rate}%` },
    ])
  ));
}

const PAINT = {
  daily: paintDaily, alltime: paintAllTime, random: paintRandom, sprint: paintSprint,
  matches: paintMatches,
};

async function paintMine() {
  if (!(await getSession())) return;
  try {
    const mine = await myRank();
    $('my-rank').textContent = mine.rank ? `#${mine.rank} All Time` : 'Unranked';
    $('my-rank-sub').textContent = `${mine.total_score} points · ${mine.rounds} rounds`;
  } catch (err) {
    console.error(err);
  }
}

async function render() {
  try {
    await PAINT[view]();
  } catch (err) {
    showError(err);
    showState($('board'), 'Could not load the board', err.message, null);
  }
}

function setView(next) {
  view = next;
  BOARDS.forEach((b) => {
    const tab = $(`tab-${b.id}`);
    if (tab) tab.setAttribute('aria-selected', String(b.id === next));
  });
  render();
}

async function main() {
  await paintAccount();

  const tabs = clear($('tabs'));
  BOARDS.forEach((b) => {
    tabs.append(el('button', {
      type: 'button', class: 'tab', id: `tab-${b.id}`, role: 'tab',
      'aria-selected': String(b.id === view),
      text: b.label,
      onclick: () => setView(b.id),
    }));
  });

  if (IS_DEMO) {
    showState($('board'), 'Supabase is not connected',
      'Add your project URL and anon key in assets/js/config.js to load rankings.',
      { href: 'index.html', label: 'Back to Home' });
    return;
  }

  await Promise.all([render(), paintMine()]);
}

main();
