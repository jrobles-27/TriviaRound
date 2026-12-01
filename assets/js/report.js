import { IS_DEMO, reportQuestion, getSession } from './api.js';
import { $, paintAccount, showState, showError } from './ui.js';

async function main() {
  await paintAccount();

  const prefill = new URLSearchParams(location.search).get('q');
  if (prefill) $('qid').value = prefill;

  if (IS_DEMO) {
    showState(
      $('panel'),
      'Supabase is not connected',
      'Add your project URL and anon key in assets/js/config.js to send reports.',
      { href: 'index.html', label: 'Back to Home' }
    );
    return;
  }

  if (!(await getSession())) {
    showState(
      $('panel'),
      'Sign in to report',
      'Reports are tied to an account so we can follow up and stop abuse.',
      { href: 'index.html', label: 'Back to Home' }
    );
    return;
  }

  $('form').addEventListener('submit', async (e) => {
    e.preventDefault();
    const btn = $('send');
    btn.disabled = true;
    btn.textContent = 'Sending';

    const raw = $('qid').value.trim();
    const qid = raw === '' ? null : Number(raw);

    if (raw !== '' && !Number.isInteger(qid)) {
      showError(new Error('The question number should be a whole number, or blank.'));
      btn.disabled = false;
      btn.textContent = 'Send Report';
      return;
    }

    try {
      await reportQuestion(qid, $('reason').value, $('detail').value.trim() || null);
      showState($('panel'), 'Report sent', 'Thank you — it is in the moderation queue.', {
        href: 'index.html',
        label: 'Back to Home',
      });
    } catch (err) {
      showError(err);
      btn.disabled = false;
      btn.textContent = 'Send Report';
    }
  });
}

main();
