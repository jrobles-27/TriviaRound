import {
  IS_DEMO, getSession, getCategories,
  adminStats, adminReports, adminSetReportStatus,
  adminQuestions, adminSetQuestionStatus, adminSaveQuestion, adminImportQuestions,
  adminSuggestions, adminSetSuggestionStatus,
  adminCategories, adminSaveCategory, adminDeleteCategory,
  adminSearchUsers, adminUserStats,
} from './api.js';
import {
  $, el, clear, paintAccount, showState, showError, fmtShortDate, fmtScore,
} from './ui.js';
import { parseCSVObjects, rowToQuestion, validateQuestion } from './csv.js';

const PANELS = ['stats', 'reports', 'suggestions', 'questions', 'add', 'import',
                'categories', 'players'];
let pendingImport = null;

/**
 * Every category, as category_counts() reports them. Held here because three
 * places read it — the question filter, the Add form and the Categories
 * table — and adding a category has to reach all of them without a reload.
 */
let cats = [];

/** The two things the header line is built from, each loaded separately. */
let lastStats = null;
let newSuggestions = null;

/* ------------------------------------------------------------- tabs */

function setPanel(name) {
  PANELS.forEach((p) => {
    $(`panel-${p}`).hidden = p !== name;
    $(`tab-${p}`).setAttribute('aria-selected', String(p === name));
  });
  if (name === 'reports') loadReports();
  if (name === 'suggestions') loadSuggestions();
  if (name === 'questions') loadQuestions();
  if (name === 'players') loadPlayers();
  if (name === 'stats') loadStats();
}

/* ------------------------------------------------------------ stats */

async function loadStats() {
  let s;
  try {
    s = await adminStats();
  } catch (err) {
    showError(err);
    return;
  }

  $('s-players').textContent = s.players.toLocaleString();
  $('s-players-sub').textContent = `${s.players_7d} joined this week`;
  $('s-rounds').textContent = s.rounds_today;
  $('s-rounds-sub').textContent = `${s.rounds_finished_today} finished`;
  $('s-questions').textContent = s.questions_live;
  $('s-questions-sub').textContent =
    `live · ${s.questions_draft} draft · ${s.questions_retired} retired`;

  lastStats = s;
  paintHead();

  const chart = clear($('s-chart'));
  chart.append(el('span', { class: 'chart__line', 'aria-hidden': 'true' }));
  const counts = s.daily_counts || [];
  const max = Math.max(1, ...counts.map((d) => d.players));
  if (!counts.length) {
    chart.append(el('span', { class: 'qa__why', text: 'No finished rounds yet.' }));
  } else {
    counts.forEach((d) => {
      chart.append(
        el('span', {
          class: 'chart__bar ' + (d.players >= max * 0.8 ? 'chart__bar--hi' : 'chart__bar--mid'),
          style: `height:${Math.max(6, Math.round((d.players / max) * 100))}%`,
          title: `${d.play_date}: ${d.players}`,
        })
      );
    });
  }

  const body = clear($('s-hardest'));
  (s.hardest || []).forEach((h) => {
    body.append(
      el('tr', {}, [
        el('td', {}, [el('span', { text: h.prompt })]),
        el('td', { class: 'num', text: `${h.accuracy}%` }),
      ])
    );
  });
  if (!(s.hardest || []).length) {
    body.append(el('tr', {}, [el('td', { text: 'Not enough answers yet.' })]));
  }
}

/**
 * The line under the title. It is built from two requests that arrive
 * separately, so each one repaints from whatever has landed so far rather
 * than overwriting the other's half.
 */
function paintHead() {
  const s = lastStats;
  if (!s) return;

  $('open-reports').textContent = `${s.reports_open} Open Reports`;
  $('open-reports-sub').textContent = [
    `${s.answers_total.toLocaleString()} answers`,
    `${s.accuracy_overall ?? '—'}% correct`,
    `${s.rooms_busy} rooms busy`,
    newSuggestions
      ? `${newSuggestions} new suggestion${newSuggestions === 1 ? '' : 's'}`
      : null,
  ].filter(Boolean).join(' · ');
}

/* ----------------------------------------------------------- reports */

async function loadReports() {
  let rows;
  try {
    rows = await adminReports($('report-filter').value);
  } catch (err) {
    showError(err);
    return;
  }

  const body = clear($('reports-body'));
  if (!rows.length) {
    body.append(el('tr', {}, [el('td', { colspan: '6', text: 'Nothing here.' })]));
    return;
  }

  rows.forEach((r) => {
    const select = el('select', { class: 'input', style: 'width:auto;padding:6px 10px' });
    ['open', 'reviewing', 'resolved', 'rejected'].forEach((s) =>
      select.append(el('option', { value: s, text: s, selected: s === r.status }))
    );
    select.addEventListener('change', async () => {
      try {
        await adminSetReportStatus(r.id, select.value);
      } catch (err) {
        showError(err);
      }
    });

    body.append(
      el('tr', {}, [
        el('td', { class: 'num', text: fmtShortDate(new Date(r.created_at)) }),
        el('td', {}, [
          r.question_id
            ? el('a', {
                href: `admin.html#q${r.question_id}`,
                text: r.prompt || `#${r.question_id}`,
              })
            : el('span', { text: '—' }),
        ]),
        el('td', { text: r.reason.replace(/_/g, ' ') }),
        el('td', { text: r.detail || '—' }),
        el('td', { text: r.reporter || '—' }),
        el('td', {}, [select]),
      ])
    );
  });
}

/* ------------------------------------------------------- suggestions */

const SUG_STATUS = ['new', 'reading', 'accepted', 'declined', 'done'];
const SUG_KIND = {
  question: 'Question', category: 'Category', feature: 'Feature',
  problem: 'Problem', other: 'Other',
};

/**
 * The Contribute queue. This existed in the database from the day the
 * Contribute page shipped and nothing ever read it, so everything players
 * sent went into a drawer nobody could open.
 */
async function loadSuggestions() {
  const filter = $('sug-filter').value;
  let rows;
  try {
    rows = await adminSuggestions(filter);
  } catch (err) {
    showError(err);
    return;
  }

  // The count in the header is the size of the queue, not of this view, so
  // only a look at the new ones can tell us anything about it.
  if (filter === 'new') {
    newSuggestions = rows.length;
    paintHead();
  }

  $('sug-note').textContent = rows.length
    ? `${rows.length} ${filter === 'all' ? 'in total' : filter}`
    : '';

  const box = clear($('suggestions-body'));
  if (!rows.length) {
    box.append(el('p', { class: 'qa__why', text: 'Nothing here.' }));
    return;
  }

  rows.forEach((s) => {
    const select = el('select', { class: 'input', style: 'width:auto;padding:6px 10px' });
    SUG_STATUS.forEach((v) =>
      select.append(el('option', { value: v, text: v, selected: v === s.status }))
    );
    select.addEventListener('change', async () => {
      select.disabled = true;
      try {
        await adminSetSuggestionStatus(s.id, select.value);
        s.status = select.value;
        // Moving something out of the view you are looking at should take it
        // off the list, or you deal with it twice. Reloading also keeps the
        // header count right, since it is the New view that counts.
        if (filter !== 'all') loadSuggestions();
      } catch (err) {
        showError(err);
        select.value = s.status;
      } finally {
        select.disabled = false;
      }
    });

    box.append(el('article', { class: 'qa' }, [
      el('div', { class: 'card__head', style: 'margin-bottom:8px' }, [
        el('span', { class: 'badge', text: SUG_KIND[s.kind] ?? s.kind }),
        el('span', { class: 'qa__prompt', style: 'margin:0', text: s.title }),
      ]),
      el('p', {
        class: 'qa__why',
        // A suggested question arrives as several lines — the options, the
        // answer, where it was checked. Collapsing them loses the shape.
        style: 'white-space:pre-wrap;margin-bottom:10px',
        text: s.body,
      }),
      el('div', { style: 'display:flex;gap:10px;align-items:center;flex-wrap:wrap' }, [
        el('span', {
          class: 'card__meta',
          text: `${s.username || 'deleted account'} · ${fmtShortDate(new Date(s.created_at))}`,
        }),
        el('span', { style: 'flex:1' }),
        s.kind === 'question'
          ? el('button', {
              class: 'btn',
              style: 'height:32px;padding:0 14px;font-size:12.5px',
              text: 'Draft It',
              onclick: () => draftFromSuggestion(s),
            })
          : null,
        select,
      ]),
    ]));
  });
}

/**
 * Carry a suggested question over to the Add form. The title is the closest
 * thing to a prompt and the body holds the options and the answer, which
 * only a person can split up — so the body goes where it can be read while
 * the rest of the form is filled in.
 */
function draftFromSuggestion(s) {
  setPanel('add');
  resetForm();
  $('f-prompt').value = s.title;
  $('f-explanation').value = s.body;
  $('f-status').value = 'draft';
  $('add-note').textContent =
    `From ${s.username || 'a player'} — split the body into the options, then clear it`;
  $('f-prompt').focus();
}

/* --------------------------------------------------------- questions */

/**
 * What the question list is currently showing. Kept in one place because
 * every control has to leave the other five alone: changing the sort must
 * not drop the category, and changing the category must put you back on
 * page one — the page you were on means nothing once the set changes.
 */
const qView = { sort: 'id', desc: true, page: 1, perPage: 50, total: 0 };

/** Pages, at least one, so "Page 1 of 0" never appears on an empty list. */
function qPageCount() {
  return Math.max(1, Math.ceil(qView.total / qView.perPage));
}

async function loadQuestions() {
  qView.page = Math.min(Math.max(1, qView.page), qPageCount());

  let res;
  try {
    res = await adminQuestions({
      search: $('q-search').value.trim() || null,
      status: $('q-status').value,
      category: $('q-category').value,
      limit: qView.perPage,
      offset: (qView.page - 1) * qView.perPage,
      sort: qView.sort,
      desc: qView.desc,
    });
  } catch (err) {
    showError(err);
    return;
  }

  const rows = res?.rows ?? [];
  qView.total = res?.total ?? 0;

  // A filter can shrink the set under the page you were on — searching from
  // page 40 would otherwise show nothing at all and look broken.
  if (!rows.length && qView.page > 1) {
    qView.page = qPageCount();
    return loadQuestions();
  }

  paintPager(rows.length);
  paintSortHeads();

  const body = clear($('questions-body'));
  if (!rows.length) {
    body.append(el('tr', {}, [el('td', { colspan: '9', text: 'No questions match.' })]));
    return;
  }

  rows.forEach((q) => {
    const select = el('select', { class: 'input', style: 'width:auto;padding:6px 10px' });
    ['draft', 'live', 'retired'].forEach((s) =>
      select.append(el('option', { value: s, text: s, selected: s === q.status }))
    );
    select.addEventListener('change', async () => {
      try {
        await adminSetQuestionStatus(q.id, select.value);
      } catch (err) {
        showError(err);
      }
    });

    body.append(
      el('tr', { id: `q${q.id}` }, [
        el('td', { class: 'num', text: String(q.id) }),
        el('td', { text: q.prompt }),
        el('td', { text: q.options[q.correct_index] ?? '—' }),
        el('td', { text: q.category }),
        el('td', { class: 'num', text: String(q.asked) }),
        el('td', { class: 'num', text: q.accuracy == null ? '—' : `${q.accuracy}%` }),
        el('td', {}, [select]),
        el('td', {
          class: 'num',
          text: q.edited ? fmtShortDate(new Date(q.updated_at)) : '—',
          title: q.edited
            ? `Last edited ${new Date(q.updated_at).toLocaleString()}`
            : 'Not edited since it was added',
        }),
        el('td', {}, [
          el('button', {
            class: 'btn',
            style: 'height:32px;padding:0 14px;font-size:12.5px',
            text: 'Edit',
            onclick: () => editQuestion(q),
          }),
        ]),
      ])
    );
  });
}

function paintPager(shown) {
  const pages = qPageCount();
  const first = qView.total ? (qView.page - 1) * qView.perPage + 1 : 0;

  $('q-count').textContent = qView.total
    ? `${qView.total.toLocaleString()} match`
    : '';
  $('q-range').textContent = qView.total
    ? `${first.toLocaleString()}–${(first + shown - 1).toLocaleString()} of ${qView.total.toLocaleString()}`
    : 'Nothing to show';
  $('q-pages').textContent = String(pages);

  // Left alone while it has focus: rewriting the box under someone who is
  // halfway through typing a page number is the one thing a jump box must
  // not do.
  if (document.activeElement !== $('q-page')) $('q-page').value = String(qView.page);
  $('q-page').max = String(pages);

  $('q-prev').disabled = qView.page <= 1;
  $('q-next').disabled = qView.page >= pages;
  $('q-pager').hidden = false;
}

/** Which column the list is sorted by, and which way. */
function paintSortHeads() {
  document.querySelectorAll('.sortbtn').forEach((b) => {
    const on = b.dataset.sort === qView.sort;
    b.classList.toggle('sortbtn--on', on);
    b.dataset.dir = on ? (qView.desc ? 'desc' : 'asc') : '';
    b.setAttribute('aria-sort', on ? (qView.desc ? 'descending' : 'ascending') : 'none');
  });
}

/**
 * Clicking the column you are already sorted by turns it round; clicking a
 * new one starts it in the order that is useful for that column. Ascending
 * ids and prompts, descending counts and dates — nobody opens a list of five
 * thousand questions to see the least answered one, or the one edited
 * longest ago, first.
 */
function sortBy(col) {
  if (qView.sort === col) qView.desc = !qView.desc;
  else {
    qView.sort = col;
    qView.desc = ['asked', 'accuracy', 'id', 'updated'].includes(col);
  }
  qView.page = 1;
  loadQuestions();
}

/**
 * Put a question in the list and nothing else: its id in the search box, every
 * filter wide open, page one. The id is the only handle an edit cannot change
 * — correcting the wording takes a question out of the search that found it,
 * and changing the status takes it out of the status filter — so this is what
 * "show me the one I just saved" has to be built on.
 */
function showInList(id) {
  $('q-search').value = String(id);
  $('q-status').value = 'all';
  $('q-category').value = 'all';
  qView.page = 1;
  setPanel('questions');
}

/**
 * Load a question into the Add form. Every field the form writes back has to
 * be filled here, including the ones further down the page: readForm() sends
 * the whole question, so a field left blank here is a field cleared on save.
 */
function editQuestion(q) {
  setPanel('add');
  $('f-id').value = q.id;
  $('f-prompt').value = q.prompt;
  [0, 1, 2, 3].forEach((i) => { $(`f-o${i}`).value = q.options[i] ?? ''; });
  $('f-correct').value = String(q.correct_index);
  $('f-category').value = q.category_slug;
  $('f-difficulty').value = q.difficulty;
  $('f-explanation').value = q.explanation ?? '';
  $('f-country').value = q.country ?? '';
  $('f-source').value = q.source_url ?? '';
  $('f-tags').value = (q.tags ?? []).join(', ');
  $('f-status').value = q.status;
  // A select handed a value it has no option for goes blank, and a blank
  // status saves as draft — which would quietly unpublish the question.
  if ($('f-status').value !== q.status) {
    $('f-status').append(el('option', { value: q.status, text: q.status }));
    $('f-status').value = q.status;
  }
  $('add-note').textContent = `Editing question ${q.id}`;
}

function initQuestionControls() {
  // Any change to what is being listed puts you back on page one. Page 40 of
  // the live questions is not page 40 of the drafts.
  const refilter = () => { qView.page = 1; loadQuestions(); };
  $('q-status').addEventListener('change', refilter);
  $('q-category').addEventListener('change', refilter);
  $('q-search').addEventListener('input', debounce(refilter, 350));

  $('q-per').addEventListener('change', () => {
    // Keep the first row of the current page in view rather than the page
    // number, which means something different at a different page size.
    const first = (qView.page - 1) * qView.perPage;
    qView.perPage = Number($('q-per').value) || 50;
    qView.page = Math.floor(first / qView.perPage) + 1;
    loadQuestions();
  });

  $('q-prev').addEventListener('click', () => { qView.page -= 1; loadQuestions(); });
  $('q-next').addEventListener('click', () => { qView.page += 1; loadQuestions(); });

  const jump = () => {
    const n = Number($('q-page').value);
    if (!Number.isFinite(n) || n < 1) {
      $('q-page').value = String(qView.page);
      return;
    }
    qView.page = Math.min(Math.round(n), qPageCount());
    loadQuestions();
  };
  // Enter jumps; leaving the box jumps too, so a typed number that is never
  // confirmed does not sit there disagreeing with the list.
  $('q-page').addEventListener('keydown', (e) => {
    if (e.key === 'Enter') { e.preventDefault(); jump(); }
  });
  $('q-page').addEventListener('blur', jump);

  document.querySelectorAll('.sortbtn').forEach((b) =>
    b.addEventListener('click', () => sortBy(b.dataset.sort))
  );
}

/* --------------------------------------------------------- add / edit */

function readForm() {
  return {
    id: $('f-id').value || null,
    prompt: $('f-prompt').value.trim(),
    options: [0, 1, 2, 3].map((i) => $(`f-o${i}`).value.trim()).filter(Boolean),
    correct_index: Number($('f-correct').value),
    category: $('f-category').value,
    difficulty: $('f-difficulty').value,
    explanation: $('f-explanation').value.trim(),
    source_url: $('f-source').value.trim(),
    country: $('f-country').value.trim(),
    status: $('f-status').value,
    tags: $('f-tags').value.split(',').map((t) => t.trim().toLowerCase().replace(/\s+/g, '-')).filter(Boolean),
  };
}

function resetForm() {
  $('add-form').reset();
  $('f-id').value = '';
  $('add-note').textContent = '';
}

async function initAddForm() {
  $('f-reset').addEventListener('click', resetForm);

  $('add-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    const q = readForm();
    const problem = validateQuestion(q);
    if (problem) {
      showError(new Error(problem));
      return;
    }
    $('f-save').disabled = true;
    try {
      const id = await adminSaveQuestion(q);
      resetForm();
      // resetForm() clears the note, so the note is written after it. The
      // button is the point: a saved question used to be a number on screen
      // and nothing to click, and the list could not look that number up.
      clear($('add-note')).append(
        el('span', { text: `Saved as question ${id} · ` }),
        el('button', {
          type: 'button',
          class: 'linkbtn',
          text: 'Show it in the list',
          onclick: () => showInList(id),
        })
      );
    } catch (err) {
      showError(err);
    } finally {
      $('f-save').disabled = false;
    }
  });
}

/* --------------------------------------------------------- categories */

/** A preview of what the database will make of the name. It decides. */
const slugify = (s) =>
  String(s).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');

const catForm = { editing: null, slugTouched: false, armed: null };

/**
 * Fill both category dropdowns from `cats`, keeping what was selected if it
 * is still there. Called again whenever a category is added or renamed, so
 * a new one can be used in Add without reloading the page.
 */
function paintCategorySelects() {
  const q = $('q-category');
  const f = $('f-category');
  const qWas = q.value || 'all';
  const fWas = f.value;

  clear(q).append(el('option', { value: 'all', text: 'Every category' }));
  clear(f);
  cats.forEach((c) => {
    q.append(el('option', { value: c.slug, text: c.name }));
    f.append(el('option', { value: c.slug, text: c.name }));
  });

  q.value = [...q.options].some((o) => o.value === qWas) ? qWas : 'all';
  if (fWas && [...f.options].some((o) => o.value === fWas)) f.value = fWas;
}

async function refreshCategories() {
  cats = await getCategories().catch(() => cats);
  paintCategorySelects();
  await loadCategories();
}

function resetCategoryForm() {
  catForm.editing = null;
  catForm.slugTouched = false;
  $('cat-form').reset();
  $('cat-form-title').textContent = 'Add a category';
  $('c-save').textContent = 'Add Category';
  $('c-reset').hidden = true;
  $('c-slug-note').textContent = 'Worked out from the name.';
  $('cat-note').textContent = '';
}

function editCategory(c) {
  catForm.editing = c.id;
  catForm.slugTouched = true;
  $('c-name').value = c.name;
  $('c-slug').value = c.slug;
  $('c-sort').value = String(c.sort_order);
  $('cat-form-title').textContent = `Edit ${c.name}`;
  $('c-save').textContent = 'Save Changes';
  $('c-reset').hidden = false;
  // Worth saying out loud: the slug is the address of that category's page.
  $('c-slug-note').textContent =
    'Changing this changes the address of its page and breaks saved links.';
  $('cat-note').textContent = '';
  $('c-name').focus();
}

/**
 * Two taps rather than a confirm box: the first arms the button, the second
 * does it. Only ever offered for a category with nothing in it.
 */
async function removeCategory(c, btn) {
  if (catForm.armed !== c.id) {
    catForm.armed = c.id;
    btn.textContent = 'Really?';
    btn.classList.add('btn--danger');
    setTimeout(() => {
      if (catForm.armed !== c.id) return;
      catForm.armed = null;
      btn.textContent = 'Delete';
      btn.classList.remove('btn--danger');
    }, 4000);
    return;
  }

  catForm.armed = null;
  btn.disabled = true;
  try {
    await adminDeleteCategory(c.id);
    if (catForm.editing === c.id) resetCategoryForm();
    $('cat-note').textContent = `Deleted ${c.name}.`;
    await refreshCategories();
  } catch (err) {
    showError(err);
    btn.disabled = false;
    btn.textContent = 'Delete';
    btn.classList.remove('btn--danger');
  }
}

function catRow(c) {
  const del = el('button', {
    type: 'button',
    class: 'btn btn--quiet',
    text: 'Delete',
    disabled: c.total > 0 ? true : null,
    title: c.total > 0
      ? `${c.total} question${c.total === 1 ? '' : 's'} are filed under this`
      : 'Nothing is filed under this',
  });
  del.addEventListener('click', () => removeCategory(c, del));

  return el('tr', {}, [
    el('td', { text: c.name }),
    el('td', {}, [el('code', { text: c.slug })]),
    el('td', { class: 'num', text: String(c.live) }),
    el('td', { class: 'num', text: String(c.draft) }),
    el('td', { class: 'num', text: String(c.sort_order) }),
    el('td', {}, [
      el('div', { style: 'display:flex;gap:6px;justify-content:flex-end' }, [
        el('button', {
          type: 'button', class: 'btn btn--quiet', text: 'Edit',
          onclick: () => editCategory(c),
        }),
        del,
      ]),
    ]),
  ]);
}

async function loadCategories() {
  let rows;
  try {
    rows = await adminCategories();
  } catch (err) {
    showError(err);
    return;
  }

  const body = clear($('cat-rows'));
  rows.forEach((c) => body.append(catRow(c)));

  const empty = rows.filter((c) => c.live === 0).length;
  $('cat-count').textContent = `${rows.length} categories`
    + (empty ? ` · ${empty} with nothing live yet` : '');
}

function initCategoryForm() {
  $('c-slug').addEventListener('input', () => { catForm.slugTouched = true; });
  $('c-name').addEventListener('input', () => {
    if (!catForm.slugTouched) $('c-slug').value = slugify($('c-name').value);
  });

  $('c-reset').addEventListener('click', resetCategoryForm);

  $('cat-form').addEventListener('submit', async (e) => {
    e.preventDefault();

    const name = $('c-name').value.trim();
    const slug = $('c-slug').value.trim() || null;
    const order = $('c-sort').value.trim();
    const wasEditing = catForm.editing;

    $('c-save').disabled = true;
    try {
      const saved = await adminSaveCategory({
        id: wasEditing,
        name,
        slug,
        sortOrder: order === '' ? null : Number(order),
      });
      resetCategoryForm();
      $('cat-note').textContent = wasEditing
        ? `Saved — ${saved.name}`
        : `Added ${saved.name}. You can file questions under it now.`;
      await refreshCategories();
    } catch (err) {
      showError(err);
    } finally {
      $('c-save').disabled = false;
    }
  });
}

/* -------------------------------------------------------- CSV import */

function renderPreview(checked) {
  const box = clear($('csv-result'));
  const bad = checked.filter((r) => r.error);

  $('csv-note').textContent =
    `${checked.length} rows · ${checked.length - bad.length} ready · ${bad.length} with problems`;

  const wrap = el('div', { class: 'tablewrap' });
  const table = el('table', { class: 'table' });
  table.append(
    el('thead', {}, [
      el('tr', {}, [
        el('th', { text: 'Row' }), el('th', { text: 'Question' }),
        el('th', { text: 'Answer' }), el('th', { text: 'Category' }),
        el('th', { text: 'Problem' }),
      ]),
    ])
  );
  const body = el('tbody');
  checked.slice(0, 200).forEach((r) => {
    body.append(
      el('tr', {}, [
        el('td', { class: 'num', text: String(r.row) }),
        el('td', { text: r.q.prompt || '—' }),
        el('td', { text: r.q.options[r.q.correct_index] ?? '—' }),
        el('td', { text: r.q.category || '—' }),
        el('td', {}, [
          r.error
            ? el('span', { class: 'badge', style: 'border-color:var(--accent-deep)', text: r.error })
            : el('span', { class: 'badge badge--on', text: 'ready' }),
        ]),
      ])
    );
  });
  table.append(body);
  wrap.append(table);
  box.append(wrap);
}

function checkRows(text) {
  const { items } = parseCSVObjects(text);
  return items.map((o, i) => {
    const q = rowToQuestion(o);
    return { row: i + 2, q, error: validateQuestion(q) };
  });
}

function initImport() {
  $('csv-file').addEventListener('change', async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    $('csv-text').value = await file.text();
    $('csv-note').textContent = `Loaded ${file.name}`;
  });

  $('csv-preview').addEventListener('click', () => {
    const text = $('csv-text').value.trim();
    if (!text) {
      showError(new Error('Choose a file or paste some rows first.'));
      return;
    }
    const checked = checkRows(text);
    if (!checked.length) {
      showError(new Error('No data rows found. The first line must be the header.'));
      return;
    }
    renderPreview(checked);
    pendingImport = checked.filter((r) => !r.error).map((r) => r.q);
    $('csv-import').disabled = pendingImport.length === 0;
  });

  $('csv-import').addEventListener('click', async () => {
    if (!pendingImport?.length) return;
    $('csv-import').disabled = true;

    // A few thousand rows in one request times out somewhere between the
    // browser, the API gateway and Postgres. Send them in batches, and keep
    // the failures from every batch so nothing is silently dropped.
    const size = Math.min(500, Math.max(25, Number($('csv-batch').value) || 200));
    const status = $('csv-status').value;
    const rows = status
      ? pendingImport.map((q) => ({ ...q, status }))
      : pendingImport;

    const box = clear($('csv-result'));
    const line = el('p', { class: 'qa__why' });
    box.append(line);

    let saved = 0;
    const failed = [];

    try {
      for (let i = 0; i < rows.length; i += size) {
        const batch = rows.slice(i, i + size);
        $('csv-note').textContent =
          `Importing ${i + 1}–${Math.min(i + size, rows.length)} of ${rows.length}`;

        const res = await adminImportQuestions(batch);
        saved += res.imported ?? 0;
        (res.rows || [])
          .filter((r) => !r.ok)
          .forEach((r) => failed.push({ ...r, row: (r.row ?? 0) + i }));

        line.textContent = `${saved} saved, ${failed.length} rejected so far…`;
      }

      $('csv-note').textContent = `Imported ${saved} of ${rows.length}`;
      line.textContent = failed.length
        ? `${saved} saved. ${failed.length} were rejected by the database:`
        : `${saved} questions saved.`;

      if (failed.length) {
        const ul = el('ul', { style: 'margin:10px 0 0;padding-left:20px' });
        failed.slice(0, 100).forEach((f) =>
          ul.append(el('li', { class: 'qa__why', text: `Row ${f.row}: ${f.error}` }))
        );
        if (failed.length > 100) {
          ul.append(el('li', { class: 'qa__why', text: `…and ${failed.length - 100} more.` }));
        }
        box.append(ul);
      }
      pendingImport = null;
    } catch (err) {
      showError(err);
      line.textContent = `Stopped after ${saved} saved. Nothing already saved was lost — `
        + 'fix the problem and import the remaining rows.';
      $('csv-import').disabled = false;
    }
  });
}

/* ------------------------------------------------------------ players */

/**
 * The same figures a player sees on their own profile, for a player an admin
 * has picked. Literally the same: admin_user_stats() and my_profile_stats()
 * share one body server-side, so there is no second version to drift.
 */

let playerSearchTimer = null;

async function loadPlayers(q = null) {
  let rows = [];
  try {
    rows = await adminSearchUsers(q, 100);
  } catch (err) {
    showError(err);
    return;
  }

  const pick = clear($('pl-pick'));
  $('pl-count').textContent = rows.length
    ? `${rows.length}${rows.length === 100 ? '+' : ''}`
    : 'none';

  if (!rows.length) {
    pick.append(el('option', { disabled: true, text: 'No players match' }));
    return;
  }

  rows.forEach((p) => {
    pick.append(el('option', {
      value: p.id,
      text: `${p.username}${p.display_name && p.display_name !== p.username
        ? ` — ${p.display_name}` : ''}  (${(p.answered ?? 0).toLocaleString()})`,
    }));
  });
}

function pstat(label, value) {
  return el('div', { class: 'modestat' }, [
    el('span', { class: 'modestat__n', text: value == null || value === '' ? '—' : String(value) }),
    el('span', { class: 'modestat__cap', text: label }),
  ]);
}

function pcard(title, meta, stats) {
  const kept = stats.filter(Boolean);
  if (!kept.length) return null;
  const card = el('div', { class: 'modecard' }, [
    el('div', { class: 'modecard__head' }, [
      el('span', { class: 'modecard__title', text: title }),
      meta ? el('span', { class: 'card__meta', text: meta }) : null,
    ]),
  ]);
  const grid = el('div', { class: 'modecard__grid' });
  kept.forEach((s) => grid.append(s));
  card.append(grid);
  return card;
}

async function showPlayer(userId) {
  const box = clear($('pl-stats'));
  box.append(el('div', { class: 'card card--pad' }, [
    el('p', { class: 'card__meta', text: 'Loading…' }),
  ]));

  let s;
  try {
    s = await adminUserStats(userId);
  } catch (err) {
    showError(err);
    clear($('pl-stats')).append(el('div', { class: 'card card--pad' }, [
      el('p', { class: 'card__meta', text: 'Could not load that player.' }),
    ]));
    return;
  }

  const out = clear($('pl-stats'));
  const pct = (v) => (v == null ? null : `${v}%`);
  const secs = (ms) => (ms == null ? null : `${(ms / 1000).toFixed(1)}s`);

  const head = el('div', { class: 'card card--pad' }, [
    el('div', { class: 'card__head' }, [
      el('span', {
        class: 'card__title',
        text: s.display_name && s.display_name !== s.username
          ? `${s.username} — ${s.display_name}`
          : s.username,
      }),
      el('span', {
        class: 'card__meta',
        text: s.joined_at ? `Joined ${fmtShortDate(new Date(s.joined_at))}` : '',
      }),
    ]),
  ]);

  const top = el('div', { class: 'modecard__grid', style: 'margin-top:4px' });
  [
    pstat('Answered', (s.answered ?? 0).toLocaleString()),
    pstat('Accuracy', s.accuracy == null ? null : `${Math.round(s.accuracy)}%`),
    pstat('Unique', (s.unique_questions ?? 0).toLocaleString()),
    pstat('Points', fmtScore(s.points)),
    pstat('Sprint best', s.sprint_best ?? 0),
    pstat('Matches won', s.matches_won ?? 0),
  ].forEach((n) => top.append(n));
  head.append(top);
  out.append(head);

  const d = s.mode_detail ?? {};
  const daily = d.daily ?? {};
  const random = d.random ?? {};
  const sprint = d.sprint ?? {};
  const match = d.match ?? {};
  const challenge = d.challenge ?? {};

  const modes = el('div', { class: 'card card--pad', style: 'margin-top:16px' }, [
    el('div', { class: 'card__head' }, [
      el('span', { class: 'card__title', text: 'By mode' }),
    ]),
  ]);

  const cards = [
    daily.played ? pcard('Daily', `${daily.played} days`, [
      pstat('Avg score', fmtScore(daily.avg_score)),
      pstat('Accuracy', pct(daily.accuracy)),
      pstat('Answered', daily.answered?.toLocaleString()),
    ]) : null,
    random.played ? pcard('Random', `${random.played} rounds`, [
      pstat('Avg a round', fmtScore(random.avg_score)),
      pstat('Accuracy', pct(random.accuracy)),
      pstat('Answered', random.answered?.toLocaleString()),
    ]) : null,
    sprint.played ? pcard('Sprint', `${sprint.played} rounds`, [
      pstat('Avg questions', sprint.avg_questions),
      pstat('Accuracy', pct(sprint.accuracy)),
      pstat('Avg time', secs(sprint.avg_ms)),
    ]) : null,
    match.played ? pcard('Match', `${match.played} matches`, [
      pstat('Avg placing', match.avg_place),
      pstat('Avg opponents', match.avg_opponents),
      pstat('Avg score', fmtScore(match.avg_score)),
      pstat('Accuracy', pct(match.accuracy)),
    ]) : null,
    challenge.played ? pcard('Challenge', `${challenge.played} played`, [
      pstat('Won', challenge.won ?? 0),
      pstat('Avg score', fmtScore(challenge.avg_score)),
      pstat('Accuracy', pct(challenge.accuracy)),
      pstat('Answered', challenge.answered?.toLocaleString()),
    ]) : null,
  ].filter(Boolean);

  if (!cards.length) {
    modes.append(el('p', { class: 'card__meta', text: 'Nothing played yet.' }));
  } else {
    cards.forEach((c) => modes.append(c));
  }
  out.append(modes);

  // Categories, strongest first, same as the player's own page.
  const cats = (s.by_category ?? []).filter((c) => c.answered > 0);
  if (cats.length) {
    const table = el('div', { class: 'card card--pad', style: 'margin-top:16px' }, [
      el('div', { class: 'card__head' }, [
        el('span', { class: 'card__title', text: 'By category' }),
      ]),
    ]);
    const wrap = el('div', { class: 'tablewrap' });
    const t = el('table', { class: 'table' });
    t.append(el('thead', {}, [
      el('tr', {}, [
        el('th', { text: 'Category' }),
        el('th', { class: 'num', text: 'Answered' }),
        el('th', { class: 'num', text: 'Correct' }),
        el('th', { class: 'num', text: 'Accuracy' }),
      ]),
    ]));
    const tb = el('tbody');
    cats.forEach((c) => {
      tb.append(el('tr', {}, [
        el('td', { text: c.name }),
        el('td', { class: 'num', text: String(c.answered) }),
        el('td', { class: 'num', text: String(c.correct) }),
        el('td', { class: 'num', text: c.accuracy == null ? '—' : `${c.accuracy}%` }),
      ]));
    });
    t.append(tb);
    wrap.append(t);
    table.append(wrap);
    out.append(table);
  }
}

function initPlayers() {
  $('pl-search').addEventListener('input', () => {
    clearTimeout(playerSearchTimer);
    playerSearchTimer = setTimeout(
      () => loadPlayers($('pl-search').value.trim() || null),
      220
    );
  });
  $('pl-pick').addEventListener('change', () => {
    if ($('pl-pick').value) showPlayer($('pl-pick').value);
  });
}

/* --------------------------------------------------------------- boot */

async function main() {
  const profile = await paintAccount();

  if (IS_DEMO) {
    showState($('gate'), 'Supabase is not connected',
      'Add your project URL and anon key in assets/js/config.js.',
      { href: 'index.html', label: 'Back to Home' });
    return;
  }
  if (!(await getSession())) {
    showState($('gate'), 'Sign in', 'This panel is for administrators.',
      { href: 'index.html', label: 'Back to Home' });
    return;
  }
  if (profile?.role !== 'admin') {
    showState($('gate'), 'Not an administrator',
      'Your account does not have the admin role.',
      { href: 'index.html', label: 'Back to Home' });
    return;
  }

  PANELS.forEach((p) => $(`tab-${p}`).addEventListener('click', () => setPanel(p)));
  $('report-filter').addEventListener('change', loadReports);
  $('sug-filter').addEventListener('change', loadSuggestions);
  initPlayers();

  cats = await getCategories().catch(() => []);
  initQuestionControls();
  await initAddForm();
  initCategoryForm();
  paintCategorySelects();
  initImport();
  setPanel('stats');

  // The counts go stale as questions are added, so the table is rebuilt each
  // time the tab is opened rather than once on the way in.
  $('tab-categories').addEventListener('click', () => {
    loadCategories().catch((err) => console.error(err));
  });

  // Once, on the way in, so the header says there is something waiting
  // without anyone having to open the tab to find out. It fills the
  // Suggestions panel at the same time, so this is not a wasted request.
  loadSuggestions().catch((err) => console.error(err));
}

function debounce(fn, ms) {
  let t;
  return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); };
}

main();
