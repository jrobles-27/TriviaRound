/* Contribute: suggest a question, a category, a feature, or report a problem.
 *
 * Separate from report.html, which is about one specific question being
 * wrong. This is about the site. */

import { IS_DEMO, getSession, addSuggestion, mySuggestions } from './api.js';
import { $, el, clear, paintAccount, showState, showError, fmtShortDate } from './ui.js';

/* A different prompt per kind: "the detail" means nothing on its own, and a
   suggested question needs the answer with it or it is unusable. */
const HINTS = {
  question: {
    label: 'The question, the options, and which one is right',
    hint: 'Include the answer and, if you can, where you checked it. '
        + 'Four options is ideal; two works for true/false.',
    placeholder: 'Which Philippine province is Mount Mayon in?\n'
               + 'A) Albay  B) Sorsogon  C) Camarines Sur  D) Masbate\n'
               + 'Answer: Albay — it sits in the Bicol Region.',
  },
  category: {
    label: 'Which category, and what would go in it',
    hint: 'A category needs enough questions to stand on its own.',
    placeholder: 'Mythology — Greek, Norse, Philippine folklore...',
  },
  feature: {
    label: 'What you would like it to do',
    hint: 'What you were trying to do, and what got in the way.',
    placeholder: '',
  },
  problem: {
    label: 'What went wrong',
    hint: 'What you did, what happened, and what you expected. '
        + 'Your browser and whether you were on a phone helps.',
    placeholder: '',
  },
  other: { label: 'Go ahead', hint: '', placeholder: '' },
};

function applyKind() {
  const kind = $('f-kind').value;
  const h = HINTS[kind] ?? HINTS.other;
  $('body-label').textContent = h.label;
  $('body-hint').textContent = h.hint;
  $('f-body').placeholder = h.placeholder;
}

const STATUS = {
  new: 'Not read yet', reading: 'Being read', accepted: 'Accepted',
  declined: 'Declined', done: 'Done',
};

async function paintMine() {
  let rows;
  try {
    rows = await mySuggestions();
  } catch (err) {
    console.error(err);
    return;
  }
  if (!rows?.length) return;

  $('mine-card').hidden = false;
  const box = clear($('mine'));
  rows.forEach((s) => {
    box.append(el('article', { class: 'qa' }, [
      el('p', { class: 'qa__prompt', text: s.title }),
      el('p', { class: 'qa__why', text: s.body.length > 220 ? `${s.body.slice(0, 220)}…` : s.body }),
      el('p', { class: 'qa__why', style: 'margin-top:8px;font-size:12.5px;opacity:.8',
        text: `${s.kind} · ${STATUS[s.status] ?? s.status} · ${fmtShortDate(new Date(s.created_at))}` }),
    ]));
  });
}

function initForm() {
  $('f-kind').addEventListener('change', applyKind);
  applyKind();

  $('suggest-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    const title = $('f-title').value.trim();
    const body = $('f-body').value.trim();

    if (body.length < 10) {
      $('send-note').textContent = 'A little more detail, please.';
      return;
    }

    $('f-send').disabled = true;
    $('send-note').textContent = 'Sending…';

    try {
      await addSuggestion($('f-kind').value, title, body);
      $('suggest-form').reset();
      applyKind();
      $('send-note').textContent = 'Sent. Thank you.';
      await paintMine();
    } catch (err) {
      $('send-note').textContent = '';
      showError(err);
    } finally {
      $('f-send').disabled = false;
    }
  });
}

async function main() {
  await paintAccount();

  if (IS_DEMO) {
    showState($('gate'), 'Supabase is not connected',
      'Add your project URL and anon key in assets/js/config.js.',
      { href: 'index.html', label: 'Back to Home' });
    return;
  }
  if (!(await getSession())) {
    showState($('gate'), 'Sign in to contribute',
      'Suggestions are tied to an account so we can follow them up.',
      { href: 'index.html', label: 'Back to Home' });
    return;
  }

  $('form-card').hidden = false;
  initForm();
  await paintMine();
}

main();
