import { IS_DEMO, archiveDates, archiveRound } from './api.js';
import { $, el, clear, paintAccount, showState, showError, renderQA, fmtDate, fmtScore } from './ui.js';

const date = new URLSearchParams(location.search).get('d');

async function listDates() {
  let rows;
  try {
    rows = await archiveDates(120);
  } catch (err) {
    showError(err);
    return;
  }

  $('subtitle').textContent = `${rows.length} rounds`;
  const list = clear($('list'));

  if (!rows.length) {
    showState(
      list,
      'Nothing archived yet',
      'A round joins the archive the day after it is played.',
      { href: 'play.html?mode=daily', label: 'Play Today' },
      'empty-archive'
    );
    return;
  }

  const grid = el('div', { class: 'grid' });
  rows.forEach((r) => {
    grid.append(
      el('a', { class: 'card mode', href: `archive.html?d=${r.play_date}` }, [
        el('span', { class: 'mode__body' }, [
          el('span', { class: 'mode__name', text: fmtDate(r.play_date) }),
          el('span', {
            class: 'mode__meta',
            text: `${r.questions} questions · ${r.players} played`,
          }),
        ]),
        el('span', {
          style: 'color:var(--icon)',
          html: '<svg width="8" height="13" viewBox="0 0 8 13" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true"><path d="M1.5 1.5L6 6.5l-4.5 5"/></svg>',
        }),
      ])
    );
  });
  list.append(grid);
}

async function showRound() {
  let data;
  try {
    data = await archiveRound(date);
  } catch (err) {
    showState($('list'), 'That round is not available', err.message, {
      href: 'archive.html',
      label: 'All Rounds',
    });
    return;
  }

  document.title = `Daily Round, ${fmtDate(date)} — Trivia Round`;
  $('eyebrow').textContent = 'Daily round';
  $('title').textContent = fmtDate(date);
  $('subtitle').textContent = `${data.questions.length} questions`;

  clear($('head-actions')).append(
    el('a', { class: 'btn', href: 'archive.html', text: 'All Rounds' }),
    el('a', { class: 'btn btn--primary', href: 'play.html?mode=daily', text: 'Play Today' })
  );

  const list = clear($('list'));
  const split = el('div', { class: 'split' });

  const main = el('section', { class: 'card card--pad split__main' });
  main.append(
    el('div', { class: 'card__head' }, [
      el('span', { class: 'card__title', text: 'Questions and answers' }),
    ])
  );
  if (data.questions.length) main.append(renderQA(data.questions));
  else main.append(el('p', { class: 'qa__why', text: 'No questions recorded for that date.' }));

  const side = el('aside', { class: 'split__side' });
  const board = el('section', { class: 'card card--pad' });
  board.append(
    el('div', { class: 'card__head', style: 'margin-bottom:6px' }, [
      el('span', { class: 'card__title', text: 'Top that day' }),
    ])
  );
  if (data.leaders.length) {
    const ol = el('ol', { class: 'ranks' });
    data.leaders.forEach((l, i) => {
      ol.append(
        el('li', {}, [
          el('span', { class: `rank__n rank__n--${i + 1}`, text: String(i + 1) }),
          el('span', { class: 'rank__name', text: l.username }),
          el('span', { class: 'rank__score', text: fmtScore(l.score) }),
        ])
      );
    });
    board.append(ol);
  } else {
    board.append(el('p', { class: 'qa__why', text: 'Nobody finished this one.' }));
  }
  side.append(board);

  split.append(main, side);
  list.append(split);
}

async function main() {
  await paintAccount();

  if (IS_DEMO) {
    showState(
      $('list'),
      'Supabase is not connected',
      'Add your project URL and anon key in assets/js/config.js to load the archive.',
      { href: 'index.html', label: 'Back to Home' }
    );
    return;
  }

  if (date) await showRound();
  else await listDates();
}

main();
