/* Home-screen app and push notifications.

   theme.js loads this on every page. It registers the service worker, keeps
   hold of Chrome's install prompt for install.html, and puts a bell in the
   nav whose panel holds one switch: notifications on this device.

   Three platform facts shape everything here:

   - On iPhone and iPad, web push exists only for a site added to the home
     screen and opened from there (iOS 16.4+). In a Safari tab there is no
     PushManager at all, so the panel says to add it first rather than
     offering a switch that cannot work.
   - iOS only shows the permission prompt when it is asked for directly inside
     a tap. Notification.requestPermission() is therefore the very first thing
     enableNotifications() does — no await before it.
   - A subscription belongs to the device and browser, not the account, so the
     server stores it against whoever is signed in and re-saving it is how an
     account switch on a shared device is picked up.

   Nothing in here may break the page. theme.js imports it dynamically and
   swallows a failure, so a broken push.js costs the bell and nothing else. */

import { VAPID_PUBLIC_KEY, isConfigured } from './config.js';

/* Resolved from this file rather than the page, so pages in subfolders work. */
const ROOT = new URL('../../', import.meta.url);
const SW_URL = new URL('sw.js', ROOT).href;
const INSTALL_URL = new URL('install.html', ROOT).href;
const APP_ICON = new URL('assets/img/apple-touch-icon.png', ROOT).href;

export const isStandalone = () =>
  window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;

/* iPadOS reports itself as a Mac; the touch points give it away. */
export const isIOS = () =>
  /iPad|iPhone|iPod/.test(navigator.userAgent)
  || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

export const isAndroid = () => /Android/i.test(navigator.userAgent);

const pushSupported = () =>
  'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;

/* ---------- service worker ---------- */

let regPromise = null;

export function registerWorker() {
  if (!('serviceWorker' in navigator)) return Promise.resolve(null);
  if (!regPromise) {
    regPromise = navigator.serviceWorker
      .register(SW_URL, { scope: ROOT.href })
      .catch((err) => {
        console.warn('Service worker not registered:', err);
        return null;
      });
  }
  return regPromise;
}

/* ---------- Chrome's install prompt ---------- */

let installEvent = null;

window.addEventListener('beforeinstallprompt', (e) => {
  // Not prevented: Chrome may still show its own banner. Keeping the event
  // just lets install.html offer a button that opens the same dialog.
  installEvent = e;
  document.dispatchEvent(new CustomEvent('tr:installable'));
});

window.addEventListener('appinstalled', () => {
  installEvent = null;
  document.dispatchEvent(new CustomEvent('tr:installed'));
});

export const canPromptInstall = () => Boolean(installEvent);

export async function promptInstall() {
  if (!installEvent) return false;
  const e = installEvent;
  installEvent = null;
  e.prompt();
  const { outcome } = await e.userChoice;
  return outcome === 'accepted';
}

/* ---------- subscription ---------- */

function keyBytes(b64url) {
  const pad = '='.repeat((4 - (b64url.length % 4)) % 4);
  const raw = atob((b64url + pad).replace(/-/g, '+').replace(/_/g, '/'));
  return Uint8Array.from(raw, (c) => c.charCodeAt(0));
}

function sameKey(buffer, bytes) {
  if (!buffer) return false;
  const a = new Uint8Array(buffer);
  return a.length === bytes.length && a.every((v, i) => v === bytes[i]);
}

/**
 * One of: 'unconfigured', 'needs-homescreen', 'unsupported', 'blocked',
 * 'on', 'off'. Signed-in state is checked separately by the panel.
 */
export async function notificationState() {
  if (!VAPID_PUBLIC_KEY || !isConfigured) return 'unconfigured';
  if (!pushSupported()) return isIOS() && !isStandalone() ? 'needs-homescreen' : 'unsupported';
  if (Notification.permission === 'denied') return 'blocked';
  const reg = await registerWorker();
  if (!reg) return 'unsupported';
  const sub = await reg.pushManager.getSubscription();
  return sub && Notification.permission === 'granted' ? 'on' : 'off';
}

/** Must be called straight from a tap: the permission request comes first. */
export async function enableNotifications() {
  const permission = await Notification.requestPermission();
  if (permission !== 'granted') {
    throw new Error(permission === 'denied'
      ? 'Notifications are blocked for this site.'
      : 'Notifications were not allowed.');
  }

  await registerWorker();
  const reg = await navigator.serviceWorker.ready;
  const key = keyBytes(VAPID_PUBLIC_KEY);

  let sub = await reg.pushManager.getSubscription();
  // A subscription made with an older key can never receive anything again.
  if (sub && !sameKey(sub.options?.applicationServerKey, key)) {
    await sub.unsubscribe();
    sub = null;
  }
  if (!sub) {
    sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key });
  }

  const { savePushSubscription } = await import('./api.js');
  try {
    await savePushSubscription(sub.toJSON());
  } catch (err) {
    // A subscription the server does not know about would look "on" here
    // and never deliver, which is worse than plainly off.
    await sub.unsubscribe().catch(() => {});
    throw err;
  }
}

export async function disableNotifications() {
  const reg = await registerWorker();
  const sub = reg && (await reg.pushManager.getSubscription());
  if (!sub) return;
  const { deletePushSubscription } = await import('./api.js');
  await deletePushSubscription(sub.endpoint).catch((err) => console.warn(err));
  await sub.unsubscribe();
}

/** Re-saves an existing subscription, so it follows whoever is signed in. */
async function resyncSubscription() {
  const reg = await registerWorker();
  const sub = reg && (await reg.pushManager.getSubscription());
  if (!sub) return;
  const { savePushSubscription } = await import('./api.js');
  await savePushSubscription(sub.toJSON()).catch((err) => console.warn(err));
}

/* ---------- the bell ---------- */

const BELL = '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 9.5a6 6 0 0112 0c0 5 2 6.5 2 6.5H4s2-1.5 2-6.5z"/><path d="M10 19.5a2.2 2.2 0 004 0"/></svg>';

const NOTES = {
  on: 'On. A reminder arrives at 8 a.m. Manila time on days you have not played the daily round yet.',
  off: 'Get a reminder at 8 a.m. Manila time on days you have not played the daily round yet.',
  'needs-homescreen': 'On iPhone and iPad, notifications only work once Trivia Round is on your home screen and you open it from there.',
  unsupported: 'This browser cannot receive notifications. Use Chrome on Android, or on iPhone add Trivia Round to your home screen first.',
  blocked: 'Notifications are blocked for this site. Allow them in your browser or phone settings, then come back here.',
  'signed-out': 'Sign in first. Reminders are tied to your account, so they can skip the days you have already played.',
};

function buildPanel() {
  const panel = document.createElement('div');
  panel.className = 'bellpop glass';
  panel.id = 'bell-panel';
  panel.setAttribute('role', 'dialog');
  panel.setAttribute('aria-label', 'Notifications');
  panel.hidden = true;
  panel.innerHTML = `
    <div class="bellpop__app">
      <img class="bellpop__icon" src="${APP_ICON}" alt="" width="30" height="30">
      <b>Trivia Round</b>
    </div>
    <label class="bellpop__row">
      ${BELL}
      <span>Notifications on this device</span>
      <input type="checkbox" class="switch" role="switch" id="bell-switch">
    </label>
    <p class="bellpop__note" id="bell-note" aria-live="polite"></p>
    <a class="bellpop__link" id="bell-install" href="${INSTALL_URL}">How to add Trivia Round to your home screen</a>`;
  return panel;
}

async function paintPanel(panel) {
  const sw = panel.querySelector('#bell-switch');
  const note = panel.querySelector('#bell-note');
  panel.querySelector('#bell-install').hidden = isStandalone();

  let state = await notificationState().catch(() => 'unsupported');
  if (state === 'on' || state === 'off') {
    const { getSession } = await import('./api.js');
    const session = await getSession().catch(() => null);
    if (!session) state = 'signed-out';
    else if (state === 'on') resyncSubscription();
  }

  sw.checked = state === 'on';
  sw.disabled = !(state === 'on' || state === 'off');
  note.textContent = NOTES[state] ?? '';
  return state;
}

function initBell() {
  const end = document.querySelector('.nav .nav__end');
  if (!end || !VAPID_PUBLIC_KEY || !isConfigured) return;

  const btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'icon-btn';
  btn.id = 'bell';
  btn.innerHTML = BELL;
  btn.setAttribute('aria-label', 'Notifications');
  btn.setAttribute('title', 'Notifications');
  btn.setAttribute('aria-expanded', 'false');
  btn.setAttribute('aria-controls', 'bell-panel');
  end.insertBefore(btn, end.querySelector('[data-theme-toggle]') || end.firstChild);

  // Anchored to .nav__end, not the nav: on a phone the nav is position:
  // static, and the panel would be placed against the whole page instead.
  const panel = buildPanel();
  end.append(panel);
  const sw = panel.querySelector('#bell-switch');
  const note = panel.querySelector('#bell-note');

  const close = () => {
    panel.hidden = true;
    btn.setAttribute('aria-expanded', 'false');
  };

  btn.addEventListener('click', () => {
    if (!panel.hidden) return close();
    panel.hidden = false;
    btn.setAttribute('aria-expanded', 'true');
    paintPanel(panel);
  });

  document.addEventListener('click', (e) => {
    if (!panel.hidden && !panel.contains(e.target) && !btn.contains(e.target)) close();
  });
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !panel.hidden) { close(); btn.focus(); }
  });

  sw.addEventListener('change', async () => {
    const wantOn = sw.checked;
    sw.disabled = true;
    // Kick off the work before anything else is awaited: see the iOS note above.
    const work = wantOn ? enableNotifications() : disableNotifications();
    note.textContent = wantOn ? 'Turning on…' : 'Turning off…';
    try {
      await work;
      await paintPanel(panel);
    } catch (err) {
      console.warn(err);
      await paintPanel(panel);
      note.textContent = `${err?.message || err} ${note.textContent}`.trim();
    }
  });
}

registerWorker();
initBell();
