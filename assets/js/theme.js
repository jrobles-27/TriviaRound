/* Light/dark toggle.
   The inline snippet in each page's <head> sets data-theme before first paint,
   so there is no flash. This module only wires up the button. */

const KEY = 'tr-theme';

function stored() {
  try {
    const v = localStorage.getItem(KEY);
    return v === 'light' || v === 'dark' ? v : null;
  } catch {
    return null;
  }
}

function systemTheme() {
  return window.matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark';
}

export function currentTheme() {
  return document.documentElement.getAttribute('data-theme') || stored() || systemTheme();
}

export function applyTheme(theme) {
  document.documentElement.setAttribute('data-theme', theme);
  try {
    localStorage.setItem(KEY, theme);
  } catch {
    /* private window or blocked storage — the page still works, it just forgets */
  }
  document.querySelectorAll('[data-theme-toggle]').forEach((btn) => paint(btn, theme));
}

const SUN = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="4.2"></circle><path d="M12 2.5v2.2M12 19.3v2.2M4.2 4.2l1.6 1.6M18.2 18.2l1.6 1.6M2.5 12h2.2M19.3 12h2.2M4.2 19.8l1.6-1.6M18.2 5.8l1.6-1.6"></path></svg>';
const MOON = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 14.5A8.5 8.5 0 019.5 4a8.5 8.5 0 1010.5 10.5z"></path></svg>';

function paint(btn, theme) {
  const next = theme === 'light' ? 'dark' : 'light';
  btn.innerHTML = theme === 'light' ? MOON : SUN;
  btn.setAttribute('aria-label', `Switch to ${next} mode`);
  btn.setAttribute('title', `Switch to ${next} mode`);
}

export function initTheme() {
  const theme = currentTheme();
  document.querySelectorAll('[data-theme-toggle]').forEach((btn) => {
    paint(btn, theme);
    btn.addEventListener('click', () => {
      applyTheme(currentTheme() === 'light' ? 'dark' : 'light');
    });
  });

  // Follow the OS only while the visitor has not chosen for themselves.
  window.matchMedia('(prefers-color-scheme: light)').addEventListener('change', (e) => {
    if (!stored()) {
      document.documentElement.removeAttribute('data-theme');
      document.querySelectorAll('[data-theme-toggle]').forEach((btn) =>
        paint(btn, e.matches ? 'light' : 'dark')
      );
    }
  });
}

initTheme();

/* The nav links collapse behind a menu button on narrow screens.
   `hidden` is the state, so the links stay in the DOM and in the accessibility
   tree when open, and genuinely vanish when closed. It has to be cleared when
   the viewport grows, or a menu left closed on a phone would still be closed
   after a rotate. */
const NARROW = window.matchMedia('(max-width: 767px)');

function initNav() {
  const toggle = document.getElementById('nav-toggle');
  const links = document.getElementById('nav-links');
  if (!toggle || !links) return;

  const collapse = (narrow) => {
    links.hidden = narrow;
    toggle.setAttribute('aria-expanded', 'false');
  };

  collapse(NARROW.matches);
  NARROW.addEventListener('change', (e) => collapse(e.matches));

  toggle.addEventListener('click', () => {
    const open = links.hidden;
    links.hidden = !open;
    toggle.setAttribute('aria-expanded', String(open));
  });

  // Tapping a link navigates, but closing first avoids a flash of open menu
  // on pages that load from cache.
  links.addEventListener('click', (e) => {
    if (e.target.closest('a') && NARROW.matches) collapse(true);
  });
}

initNav();

/* The service worker and the notification bell. Loaded dynamically and
   allowed to fail: every page runs this file, and nothing in push.js is worth
   losing the theme toggle or the menu over. */
import('./push.js').catch((err) => console.warn('Notifications unavailable:', err));

/* The staggered entrance starts at opacity 0, so it only runs once the page
   is genuinely visible. A background tab throttles animations, and content
   that waits on an animation it never gets would stay invisible. */
function armEntrance() {
  if (document.visibilityState !== 'visible') return false;
  document.documentElement.classList.add('tr-animate');
  return true;
}

if (!armEntrance()) {
  document.addEventListener('visibilitychange', function once() {
    if (armEntrance()) document.removeEventListener('visibilitychange', once);
  });
}
