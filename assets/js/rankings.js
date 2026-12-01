import { IS_DEMO, getDailyLeaderboard, allTimeLeaderboard, myRank, getSession } from './api.js';
import { $, el, clear, paintAccount, showState, showError, avatarSVG } from './ui.js';

/** Avatar plus name, for a table cell. */
const player = (name) =>
  el('span', { style: 'display:flex;align-items:center;gap:10px' }, [
    el('span', {
      class: 'avatar avatar--art',
      style: 'width:28px;height:28px',
      html: avatarSVG(name, { size: 28 }),
    }),
    el('span', { text: name }),
  ]);

let view = 'today';

function table(headers, rows) {
  const wrap = el('div', { class: 'tablewrap' });
  const t = el('table', { class: 'table' });
  const thead = el('thead');
  const tr = el('tr');
  headers.forEach((h) => tr.append(el('th', { text: h })));
  thead.append(tr);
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
      r.append(
        el('td', { class: c && c.num ? 'num' : null, text: c && c.num ? c.num : c ?? '—' })
      );
    });
    tbody.append(r);
  });
  t.append(thead, tbody);
  wrap.append(t);
  return wrap;
}

async function paintToday() {
  const rows = await getDailyLeaderboard(50);
  const board = clear($('board'));
  board.append(
    el('div', { class: 'card__head' }, [
      el('span', { class: 'card__title', text: "Today's round" }),
      el('span', { class: 'card__meta', text: `${rows.length} finished` }),
    ])
  );
  if (!rows.length) {
    showState(board, 'No scores yet today', 'Be the first to finish the round.',
      { href: 'play.html?mode=daily', label: 'Play Today' }, 'empty-board');
    return;
  }
  board.append(
    table(
      ['#', 'Player', 'Correct', 'Score'],
      rows.map((r, i) => [
        { num: String(i + 1) },
        player(r.username),
        { num: `${r.correct_count}/10` },
        { num: String(r.score) },
      ])
    )
  );
}

async function paintAllTime() {
  const rows = await allTimeLeaderboard(50);
  const board = clear($('board'));
  board.append(
    el('div', { class: 'card__head' }, [
      el('span', { class: 'card__title', text: 'All time' }),
      el('span', { class: 'card__meta', text: 'Daily rounds only' }),
    ])
  );
  if (!rows.length) {
    showState(board, 'No finished rounds yet', 'The all-time board fills up as people play.',
      { href: 'play.html?mode=daily', label: 'Play Today' }, 'empty-board');
    return;
  }
  board.append(
    table(
      ['#', 'Player', 'Rounds', 'Accuracy', 'Total'],
      rows.map((r, i) => [
        { num: String(i + 1) },
        player(r.username),
        { num: String(r.rounds) },
        { num: r.accuracy == null ? '—' : `${r.accuracy}%` },
        { num: String(r.total_score) },
      ])
    )
  );
}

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
    if (view === 'today') await paintToday();
    else await paintAllTime();
  } catch (err) {
    showError(err);
    showState($('board'), 'Could not load the board', err.message, null);
  }
}

function setView(next) {
  view = next;
  $('tab-today').setAttribute('aria-selected', String(next === 'today'));
  $('tab-all').setAttribute('aria-selected', String(next === 'all'));
  render();
}

async function main() {
  await paintAccount();

  if (IS_DEMO) {
    showState(
      $('board'),
      'Supabase is not connected',
      'Add your project URL and anon key in assets/js/config.js to load rankings.',
      { href: 'index.html', label: 'Back to Home' }
    );
    return;
  }

  $('tab-today').addEventListener('click', () => setView('today'));
  $('tab-all').addEventListener('click', () => setView('all'));

  await Promise.all([render(), paintMine()]);
}

main();
