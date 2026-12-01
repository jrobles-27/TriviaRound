/* Trivia Round — service worker.

   It lives at the site root so its scope covers every page; a worker under
   assets/js/ could only control pages under assets/js/.

   It does two things: it shows push notifications, and it opens the right
   page when one is tapped. It deliberately does not cache anything. The pages
   already bust their own caches with tools/version_assets.py, and a fetch
   cache here would be a second, separate copy of the site that can go stale
   on its own — the one failure that versioning exists to prevent. Installing
   to the home screen does not need one. */

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

const ICON = 'assets/img/icon-192.png';

self.addEventListener('push', (event) => {
  let data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch {
    data = { body: event.data ? event.data.text() : '' };
  }

  const title = data.title || 'Trivia Round';
  event.waitUntil(
    self.registration.showNotification(title, {
      body: data.body || "Today's ten questions are ready.",
      icon: ICON,
      badge: ICON,
      // Same tag replaces rather than stacks: two reminders for the same day
      // should never sit side by side.
      tag: data.tag || 'trivia-round',
      data: { url: data.url || './index.html' },
    })
  );
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const target = new URL(event.notification.data?.url || './index.html', self.registration.scope).href;

  event.waitUntil((async () => {
    const open = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    // Reuse an open window if there is one, rather than stacking a new one.
    for (const client of open) {
      if (client.url.startsWith(self.registration.scope) && 'focus' in client) {
        await client.focus();
        if ('navigate' in client) return client.navigate(target);
        return undefined;
      }
    }
    return self.clients.openWindow(target);
  })());
});
