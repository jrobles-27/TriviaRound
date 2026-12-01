/* The profile page: your details, your numbers, and the way out.
 *
 * Signing out lives here, behind a button that says so. The account pill in
 * the nav used to do it on click, which meant clicking your own name logged
 * you out with no warning. */

import {
  IS_DEMO, getSession, getProfile, signOut, updateMyProfile, myProfileStats,
} from './api.js';
import { $, el, clear, paintAccount, showState, showError, avatarMarkup } from './ui.js';

let profile = null;
/** null means "keep the Google picture"; a seed means use a drawn avatar. */
let avatarChoice = null;

/* ---------- details ---------- */

function fillForm(p) {
  $('f-username').value = p.username ?? '';
  $('f-display').value = p.display_name ?? '';
  $('f-country').value = p.country ?? '';
  $('title').textContent = p.display_name || p.username || 'You';
  $('acct-note').textContent = p.role === 'admin'
    ? 'You are an administrator.'
    : 'Signed in with Google.';
}

/**
 * Avatar choices: the Google picture, or one of four drawn from a seed.
 * No uploads — a file picker means a storage bucket and moderating whatever
 * people put in it, which is a bigger decision than a profile page.
 */
function paintAvatarChoice(p) {
  const box = clear($('avatar-choice'));
  const google = p.avatar_url && p.avatar_url.startsWith('http') ? p.avatar_url : null;

  const option = (label, seed, url) => {
    const picked = (url ?? null) === (avatarChoice ?? null);
    const chip = el('button', {
      type: 'button',
      class: 'chip' + (picked ? ' chip--on' : ''),
      'aria-pressed': String(picked),
      onclick: () => { avatarChoice = url ?? null; paintAvatarChoice(p); },
    }, [
      el('span', {
        class: 'avatar avatar--art',
        style: 'width:26px;height:26px',
        html: avatarMarkup(url, seed, 26),
      }),
      label,
    ]);
    return chip;
  };

  if (google) box.append(option('Google photo', p.username, google));
  ['a', 'b', 'c', 'd'].forEach((suffix, i) => {
    const seed = `${p.username}-${suffix}`;
    box.append(option(`Drawn ${i + 1}`, seed, `tr:${seed}`));
  });
}

/* ---------- numbers ---------- */

function paintStats(s) {
  $('s-accuracy').textContent = s.accuracy == null ? '—' : `${Math.round(s.accuracy)}%`;
  $('s-answered').textContent = (s.answered ?? 0).toLocaleString();
  $('s-unique').textContent = (s.unique_questions ?? 0).toLocaleString();
  $('s-sprint').textContent = s.sprint_best ?? 0;

  const unique = s.unique_questions ?? 0;
  const live = s.live_questions ?? 0;
  $('s-seen').textContent = live
    ? `You have seen ${unique.toLocaleString()} of ${live.toLocaleString()} questions — `
      + `${Math.round((unique / live) * 100)}% of the bank.`
    : '';

  const modes = clear($('mode-rows'));
  const order = ['daily', 'random', 'sprint', 'match', 'free'];
  const names = { daily: 'Daily', random: 'Random', sprint: 'Sprint', match: 'Match', free: 'Free play' };
  const entries = Object.entries(s.by_mode ?? {})
    .sort((a, b) => order.indexOf(a[0]) - order.indexOf(b[0]));

  if (!entries.length) {
    modes.append(el('p', { class: 'card__meta', text: 'Nothing played yet.' }));
  } else {
    entries.forEach(([mode, m]) => {
      const pct = m.answered ? Math.round((m.correct / m.answered) * 100) : 0;
      modes.append(el('div', { style: 'display:flex;align-items:center;gap:10px;font-size:14.5px' }, [
        el('span', { class: 'rank__name', text: names[mode] ?? mode }),
        el('span', { class: 'card__meta', style: 'flex:none', text: `${m.answered} answered` }),
        el('span', { class: 'rank__score', text: `${pct}%` }),
      ]));
    });
  }

  const rows = clear($('cat-rows'));
  (s.by_category ?? []).forEach((c) => {
    rows.append(el('tr', {}, [
      el('td', { text: c.name }),
      el('td', { class: 'num', text: String(c.answered) }),
      el('td', { class: 'num', text: String(c.correct) }),
      el('td', { class: 'num', text: c.accuracy == null ? '—' : `${c.accuracy}%` }),
      el('td', { class: 'num', style: 'color:var(--muted)', text: String(c.live) }),
    ]));
  });
}

/* ---------- saving ---------- */

function initForm() {
  $('profile-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    $('f-save').disabled = true;
    $('save-note').textContent = 'Saving…';

    const patch = {
      username: $('f-username').value.trim(),
      display_name: $('f-display').value.trim(),
      country: $('f-country').value.trim(),
    };
    // Only send the avatar when it was actually chosen, so saving a name
    // never quietly replaces the picture.
    if (avatarChoice !== null) patch.avatar_url = avatarChoice;

    try {
      profile = await updateMyProfile(patch);
      fillForm(profile);
      paintAvatarChoice(profile);
      $('save-note').textContent = 'Saved.';
      await paintAccount();
    } catch (err) {
      $('save-note').textContent = '';
      showError(err);
    } finally {
      $('f-save').disabled = false;
    }
  });

  $('signout').addEventListener('click', async () => {
    await signOut();
    location.href = 'index.html';
  });
}

/* ---------- boot ---------- */

async function main() {
  await paintAccount();

  if (IS_DEMO) {
    showState($('gate'), 'Supabase is not connected',
      'Add your project URL and anon key in assets/js/config.js.',
      { href: 'index.html', label: 'Back to Home' });
    return;
  }
  if (!(await getSession())) {
    showState($('gate'), 'Sign in to see your profile',
      'Your streak, accuracy and record are tied to your account.',
      { href: 'index.html', label: 'Back to Home' });
    return;
  }

  $('body').hidden = false;
  initForm();

  const [p, stats] = await Promise.allSettled([getProfile(), myProfileStats()]);

  if (p.status === 'fulfilled' && p.value) {
    profile = p.value;
    avatarChoice = profile.avatar_url ?? null;
    fillForm(profile);
    paintAvatarChoice(profile);
  } else if (p.status === 'rejected') {
    showError(p.reason);
  }

  if (stats.status === 'fulfilled') paintStats(stats.value);
  else showError(stats.reason);
}

main();
