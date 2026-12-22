/* Small helpers shared by every page. */

import { IS_DEMO, getSession, getProfile, signInWithGoogle, signOut } from './api.js';
import { avatarSVG, avatarFile } from './avatar.js';
import { scene } from './art.js';

export { avatarSVG, avatarFile, AVATARS } from './avatar.js';
export { mascot, scene } from './art.js';
export { iconMarkup, categoryIcon } from './icons.js';

export const $ = (id) => document.getElementById(id);
/** The hue set from theme.css, for colouring chips, dots and tiles by index. */
export const DOTS = [
  'var(--h1)', 'var(--h2)', 'var(--h3)', 'var(--h4)', 'var(--h5)',
  'var(--h6)', 'var(--h7)', 'var(--h8)', 'var(--h9)', 'var(--h10)',
];

/** Matching .hue-N utility class, so a whole tile takes one hue. */
export const hueClass = (i) => `hue-${(i % 10) + 1}`;

/** Build an element without touching innerHTML, so text is never parsed. */
export function el(tag, props = {}, kids = []) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v == null || v === false) continue;
    if (k === 'class') node.className = v;
    else if (k === 'text') node.textContent = v;
    else if (k === 'html') node.innerHTML = v;
    else if (k === 'style') node.style.cssText = v;
    else if (k.startsWith('on') && typeof v === 'function') node.addEventListener(k.slice(2), v);
    else node.setAttribute(k, v === true ? '' : String(v));
  }
  for (const kid of [].concat(kids)) {
    if (kid == null) continue;
    node.append(kid instanceof Node ? kid : document.createTextNode(String(kid)));
  }
  return node;
}

export function clear(node) {
  while (node && node.firstChild) node.removeChild(node.firstChild);
  return node;
}

export function initials(name) {
  return (
    (name || '?')
      .split(/\s+/)
      .slice(0, 2)
      .map((w) => w[0] || '')
      .join('')
      .toUpperCase() || '?'
  );
}

/** For values that go inside a double-quoted HTML attribute. */
function escapeAttr(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/"/g, '&quot;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

/**
 * Avatar markup for a profile row.
 *
 * `avatar_url` holds one of four things: an http URL (the Google picture),
 * `av:<key>` for one of the characters in assets/avatars, `tr:<seed>` for one
 * of the drawn avatars, or nothing at all. Anything else is drawn locally, so
 * a stored token never reaches an <img src> and renders as a broken image.
 *
 * The URL is escaped and the `av:` key has to be one we ship. This value is
 * another player's, it is free text in the database, and it lands in an
 * <img src> on everybody's leaderboard.
 */
export function avatarMarkup(avatarUrl, seed, size = 30) {
  const img = (src) =>
    `<img src="${escapeAttr(src)}" alt="" width="${size}" height="${size}"`
    + ' style="width:100%;height:100%;border-radius:999px;object-fit:cover">';

  if (avatarUrl && /^https?:\/\//.test(avatarUrl)) return img(avatarUrl);

  if (avatarUrl && avatarUrl.startsWith('av:')) {
    const file = avatarFile(avatarUrl.slice(3));
    if (file) return img(file);
  }

  const drawn = avatarUrl && avatarUrl.startsWith('tr:') ? avatarUrl.slice(3) : seed;
  return avatarSVG(drawn || seed || '?', { size });
}

/* The admin panel is deliberately not linked from the nav. It is reached by
   its URL, admin.html, and from the button on the profile page. Nothing is
   protected by that: every admin_* function asks the database `is_admin()`
   and refuses on its own. */

/** Signed-out shows "Sign In"; signed-in links to the profile page. */
export async function paintAccount() {
  const pill = $('account');
  if (!pill) return null;

  const session = await getSession();

  if (!session) {
    $('account-name').textContent = IS_DEMO ? 'Set Up Supabase' : 'Sign In';
    const av = $('avatar');
    if (av) av.textContent = '?';
    pill.onclick = (e) => {
      e.preventDefault();
      if (!IS_DEMO) signInWithGoogle().catch((err) => showError(err));
    };
    return null;
  }

  const profile = await getProfile().catch(() => null);
  const name = profile?.display_name || profile?.username || session.user.email;
  $('account-name').textContent = name;

  const av = $('avatar');
  if (av) {
    av.classList.add('avatar--art');
    av.textContent = '';
    av.innerHTML = avatarMarkup(profile?.avatar_url, profile?.username || name, 30);
  }

  // Signed in, the pill is a link to your profile. It used to sign you out on
  // click, with no warning and no way back — clicking your own name is not a
  // request to leave. Signing out lives on the profile page, behind a button
  // that says so.
  pill.setAttribute('href', 'profile.html');
  pill.onclick = null;

  return profile;
}

/**
 * Replaces a container with a short message.
 * `art` names a scene from art.js ('empty-board', 'empty-archive',
 * 'round-complete', 'no-questions') or a mascot mood.
 */
export function showState(container, title, detail, action, art) {
  const box = typeof container === 'string' ? $(container) : container;
  if (!box) return;
  clear(box);
  box.append(
    el('div', { class: 'state' }, [
      art ? el('div', { class: 'state__art', html: scene(art, 190) }) : null,
      el('strong', { text: title }),
      detail ? document.createTextNode(detail) : null,
      action
        ? el('div', { style: 'margin-top:22px' }, [
            el('a', { class: 'btn btn--primary', href: action.href, text: action.label }),
          ])
        : null,
    ])
  );
}

export function showError(err) {
  console.error(err);
  const msg = err?.message || String(err);
  const bar = $('error-bar');
  if (bar) {
    bar.textContent = msg;
    bar.hidden = false;
  }
  return msg;
}

export function fmtDate(d) {
  const date = d instanceof Date ? d : new Date(`${d}T00:00:00`);
  return date.toLocaleDateString(undefined, { day: 'numeric', month: 'long', year: 'numeric' });
}

export function fmtShortDate(d) {
  const date = d instanceof Date ? d : new Date(`${d}T00:00:00`);
  return date.toLocaleDateString(undefined, { day: 'numeric', month: 'short' });
}

/**
 * A score, short enough to sit in a table cell: a whole number under a
 * thousand, then 2.4K, then 1.1M.
 *
 * The decimal is truncated, not rounded, so a score never reads as more than
 * it is — 1,999 is 1.9K and 999,999 is 999.9K, where rounding would print
 * 2.0K and the impossible 1000.0K. A trailing .0 is dropped, because 1K says
 * the same as 1.0K with one character less.
 *
 * Counts of things — questions answered, rounds played — are left alone: they
 * are read as quantities, not sizes, and 1,843 is clearer than 1.8K.
 */
export function fmtScore(n) {
  const v = Number(n);
  if (n == null || !Number.isFinite(v)) return '—';

  const sign = v < 0 ? '-' : '';
  // Rounded before the band is chosen, not after: an average of 999.6 is a
  // thousand, and deciding first would print the four digits this is here to
  // avoid.
  const a = Math.round(Math.abs(v));
  if (a < 1000) return sign + String(a);

  const [div, suffix] = a < 1e6 ? [1e3, 'K'] : [1e6, 'M'];
  const scaled = Math.floor((a / div) * 10) / 10;
  return sign + (Number.isInteger(scaled) ? String(scaled) : scaled.toFixed(1)) + suffix;
}

/**
 * The same score written out in full, grouped: 2,431 rather than 2.4K.
 *
 * For the match room, where a handful of people watch single questions land
 * and the exact figure is the point. Shortening to 2.4K there hides the ten
 * points somebody has just taken the lead by, which is the one number the
 * room is actually looking at.
 */
export function fmtFullScore(n) {
  const v = Number(n);
  if (n == null || !Number.isFinite(v)) return '—';
  return Math.round(v).toLocaleString('en-US');
}

/** Past questions with their answers — the indexable content. */
export function renderQA(questions) {
  const frag = document.createDocumentFragment();
  questions.forEach((q) => {
    const opts = el('ul', { class: 'qa__opts' });
    (q.options || []).forEach((text, i) => {
      const right = i === q.correct_index;
      opts.append(
        el('li', {
          class: 'qa__opt' + (right ? ' qa__opt--right' : ''),
          text: right ? `${text} ✓` : text,
        })
      );
    });

    const meta = [q.category, ...(q.tags || [])].filter(Boolean).join(' · ');

    frag.append(
      el('article', { class: 'qa' }, [
        el('p', { class: 'qa__prompt', text: q.prompt }),
        opts,
        q.explanation ? el('p', { class: 'qa__why', text: q.explanation }) : null,
        el('p', {
          class: 'qa__why',
          style: 'margin-top:8px;font-size:12px;opacity:.8',
          text: meta,
        }),
      ])
    );
  });
  return frag;
}

/** Signed-in guard for pages that need an account. */
export async function requireAuth(container) {
  const session = await getSession();
  if (session) return session;
  showState(
    container,
    IS_DEMO ? 'Supabase is not connected' : 'Sign in to continue',
    IS_DEMO
      ? 'Add your project URL and anon key in assets/js/config.js.'
      : 'Use the Sign In button at the top right.',
    null
  );
  return null;
}
