import { IS_DEMO, getCategories, categoryPage } from './api.js';
import {
  $, el, clear, hueClass, paintAccount, showState, showError, renderQA, categoryIcon,
} from './ui.js';

const slug = new URLSearchParams(location.search).get('c');

async function listAll() {
  const list = $('list');
  let cats;
  try {
    cats = await getCategories();
  } catch (err) {
    showError(err);
    return;
  }

  $('subtitle').textContent = `${cats.length} categories`;
  clear(list);

  const grid = el('div', { class: 'grid' });
  cats.forEach((c, i) => {
    grid.append(
      el('a', {
        class: `card mode ${hueClass(i)}`,
        href: `categories.html?c=${encodeURIComponent(c.slug)}`,
      }, [
        el('span', { class: 'mode__icon', html: categoryIcon(c.slug, { size: 22 }) }),
        el('span', { class: 'mode__body' }, [
          el('span', { class: 'mode__name', text: c.name }),
          el('span', { class: 'mode__meta', text: `${c.question_count} questions` }),
        ]),
        el('span', {
          class: 'card__link',
          style: 'color:var(--icon)',
          html: '<svg width="8" height="13" viewBox="0 0 8 13" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true"><path d="M1.5 1.5L6 6.5l-4.5 5"/></svg>',
        }),
      ])
    );
  });
  list.append(grid);

  list.append(
    el('p', {
      class: 'qa__why',
      style: 'margin-top:26px',
      text: 'A question also records the country it is about, where it has one, '
          + 'so a question can be both History and the Philippines.',
    })
  );
}

async function showCategory() {
  const list = $('list');
  let data;
  try {
    data = await categoryPage(slug, 60);
  } catch (err) {
    showState(list, 'Category not found', 'Try the full list instead.', {
      href: 'categories.html',
      label: 'All Categories',
    });
    return;
  }

  document.title = `${data.name} Trivia Questions — Trivia Round`;
  $('eyebrow').textContent = 'Category';
  $('title').textContent = data.name;
  $('subtitle').textContent = `${data.live_count} questions in rotation`;

  clear($('head-actions')).append(
    el('a', { class: 'btn', href: 'categories.html', text: 'All Categories' }),
    el('a', {
      class: 'btn btn--primary',
      href: `play.html?mode=random&category=${encodeURIComponent(data.slug)}`,
      text: 'Play This Category',
    })
  );

  clear(list);

  const card = el('section', { class: 'card card--pad' });
  card.append(
    el('div', { class: 'card__head' }, [
      el('span', { class: 'card__title', text: 'Past questions' }),
      el('span', {
        class: 'card__meta',
        text: `${data.questions.length} already used in a daily round`,
      }),
    ])
  );

  if (!data.questions.length) {
    showState(
      card,
      'Nothing here yet',
      'A question only appears once it has been used in a daily round, '
        + 'so today’s stay unspoiled.',
      { href: `play.html?mode=random&category=${encodeURIComponent(data.slug)}`, label: 'Play It Anyway' },
      'no-questions'
    );
  } else {
    card.append(renderQA(data.questions));
  }

  list.append(card);
}

async function main() {
  await paintAccount();

  // The list works on sample data; a single category's past questions needs the database.
  if (slug && IS_DEMO) {
    showState(
      $('list'),
      'Supabase is not connected',
      'Add your project URL and anon key in assets/js/config.js to load past questions.',
      { href: 'categories.html', label: 'All Categories' }
    );
    return;
  }

  if (slug) await showCategory();
  else await listAll();
}

main();
