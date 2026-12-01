/* Trivia Round — the icon set.
   Original line icons, drawn to one spec so they sit together:
   24x24 box, stroke only, 1.8 weight, round caps and joins, currentColor.
   No external library, nothing to license, and they inherit the hue of
   whatever they sit in. */

export const ICONS = {
  /* ---- categories ---- */
  history:
    '<path d="M7 3h10M7 21h10M8.2 3v3.1c0 2 1.6 3.3 3.8 5.7 2.2-2.4 3.8-3.7 3.8-5.7V3M8.2 21v-3.1c0-2 1.6-3.3 3.8-5.7 2.2 2.4 3.8 3.7 3.8 5.7V21"/>',
  science:
    '<path d="M9.6 3v6.3L5 17.5A2.6 2.6 0 007.2 21h9.6a2.6 2.6 0 002.2-3.5L14.4 9.3V3M8.2 3h7.6M7.4 14.2h9.2"/>',
  mathematics:
    '<path d="M4 7h16M8.4 7v11M15.2 7v8.6a2.4 2.4 0 002.4 2.4H19"/>',
  geography:
    '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.6 2.5 4 5.6 4 9s-1.4 6.5-4 9c-2.6-2.5-4-5.6-4-9s1.4-6.5 4-9z"/>',
  technology:
    '<rect x="7" y="7" width="10" height="10" rx="2.2"/><path d="M10 3v4M14 3v4M10 17v4M14 17v4M3 10h4M3 14h4M17 10h4M17 14h4"/>',
  literature:
    '<path d="M12 6.6C10.4 5.1 8.4 4.5 4.4 4.5V18c4 0 6 .6 7.6 2.1 1.6-1.5 3.6-2.1 7.6-2.1V4.5c-4 0-6 .6-7.6 2.1zM12 6.6v13.5"/>',
  'film-tv':
    '<rect x="3" y="8" width="18" height="12" rx="2.2"/><path d="M3.4 8l2.3-3.9 15.1 2.3L20.4 8M9.6 8L7.2 4.4M14.8 8.5l-2.4-3.7"/>',
  music:
    '<path d="M9.2 17.6V5.6l10.6-2v11.6"/><circle cx="6.6" cy="17.8" r="2.6"/><circle cx="17.2" cy="15.6" r="2.6"/>',
  sport:
    '<circle cx="12" cy="12" r="9"/><path d="M12 7.4l3.5 2.5-1.3 4.1H9.8L8.5 9.9zM12 3v4.4M4.4 9.6l4.1.3M19.6 9.6l-4.1.3M7.4 19.4l2.4-5.4M16.6 19.4l-2.4-5.4"/>',
  'health-body':
    '<path d="M12 20.3l-1.3-1.2C6 14.9 3 12.2 3 8.9A4.9 4.9 0 017.9 4c1.6 0 3.2.8 4.1 2 .9-1.2 2.5-2 4.1-2A4.9 4.9 0 0121 8.9c0 3.3-3 6-7.7 10.2z"/>',
  food:
    '<path d="M7.4 3v6.2a2.3 2.3 0 004.6 0V3M9.7 11.5V21M17 3c1.4 1.7 1.9 3.7 1.9 5.7 0 1.7-.6 2.7-1.9 3.1V21"/>',
  'art-design':
    '<path d="M12 3a9 9 0 000 18c.95 0 1.7-.75 1.7-1.7 0-.44-.18-.84-.45-1.14-.28-.3-.45-.7-.45-1.16 0-.95.77-1.7 1.7-1.7H16.2A4.8 4.8 0 0021 10.5C21 6.36 16.97 3 12 3z"/><circle cx="7.6" cy="11.8" r="1.05"/><circle cx="10.4" cy="7.8" r="1.05"/><circle cx="15.2" cy="8.3" r="1.05"/>',
  language:
    '<path d="M21 12.4a8 8 0 01-8 8c-1.4 0-2.7-.3-3.8-.9L4 21l1.4-4.1A8 8 0 1121 12.4z"/><path d="M9.9 14.8l2.6-5.8 2.6 5.8M10.8 13h3.4"/>',
  business:
    '<rect x="3" y="7.4" width="18" height="12.2" rx="2.4"/><path d="M8.5 7.4V6a2 2 0 012-2h3a2 2 0 012 2v1.4M3 13h18"/>',
  politics:
    '<path d="M12 3.2L21 9.4H3zM3.4 9.4h17.2M6.2 9.4V18M10.1 9.4V18M13.9 9.4V18M17.8 9.4V18M4.2 18h15.6M3 21h18"/>',
  philippines:
    '<path d="M12 21.2s7-6.2 7-11.2a7 7 0 10-14 0c0 5 7 11.2 7 11.2z"/><circle cx="12" cy="9.9" r="2.6"/>',

  /* ---- interface ---- */
  play: '<path d="M8 5.2l11 6.8-11 6.8z"/>',
  calendar:
    '<rect x="4" y="5" width="16" height="16" rx="2.6"/><path d="M8 3v4M16 3v4M4 11h16"/>',
  users:
    '<circle cx="9" cy="8" r="3.2"/><circle cx="17" cy="9.5" r="2.6"/><path d="M3.5 19c0-3 2.5-5 5.5-5s5.5 2 5.5 5M16 19c0-2.2.8-3.6 2-4.3"/>',
  archive:
    '<rect x="3" y="7" width="18" height="13" rx="2.4"/><path d="M6 7V5.4A2.4 2.4 0 018.4 3h7.2A2.4 2.4 0 0118 5.4V7M9.6 12.4h4.8"/>',
  trophy:
    '<path d="M8 4h8v5.2a4 4 0 01-8 0zM8 6H5.6A2.6 2.6 0 008.2 10.8M16 6h2.4A2.6 2.6 0 0115.8 10.8M12 13.2V17M9 20.2h6M10.2 17h3.6a2 2 0 012 2v1.2h-7.6V19a2 2 0 012-2z"/>',
  flame: '<path d="M12 3c3 4 6 5.6 6 9.6a6 6 0 01-12 0C6 9 9 7 12 3z"/>',
  target:
    '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1.5" fill="currentColor" stroke="none"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7.4V12l3 2"/>',
  check: '<path d="M5 12.8l4.6 4.6L19 7"/>',
  close: '<path d="M6.2 6.2l11.6 11.6M17.8 6.2L6.2 17.8"/>',
  chevron: '<path d="M9.2 5l7 7-7 7"/>',
  search: '<circle cx="10.6" cy="10.6" r="6.6"/><path d="M15.4 15.4L21 21"/>',
  bell: '<path d="M6 10a6 6 0 0112 0c0 5 2 6 2 6H4s2-1 2-6zM10 20h4"/>',
  sparkle:
    '<path d="M12 3l1.9 5.3L19 10l-5.1 1.7L12 17l-1.9-5.3L5 10l5.1-1.7z"/><path d="M18.5 15.5l.7 1.9 1.8.6-1.8.6-.7 1.9-.7-1.9-1.8-.6 1.8-.6z"/>',
  question:
    '<circle cx="12" cy="12" r="9"/><path d="M9.5 9.4a2.6 2.6 0 114.6 1.9c-1 .9-2.1 1.4-2.1 2.7"/><path d="M12 17.2h.01"/>',
};

/** Which icon each category uses. Falls back to the question mark. */
export const CATEGORY_ICONS = {
  history: 'history',
  science: 'science',
  mathematics: 'mathematics',
  geography: 'geography',
  technology: 'technology',
  literature: 'literature',
  'film-tv': 'film-tv',
  music: 'music',
  sport: 'sport',
  'health-body': 'health-body',
  food: 'food',
  'art-design': 'art-design',
  language: 'language',
  business: 'business',
  politics: 'politics',
  philippines: 'philippines',
};

/**
 * Markup for one icon.
 * Decorative by default; pass a label to expose it to screen readers.
 */
export function iconMarkup(name, { size = 20, label = null, width = 1.8 } = {}) {
  const body = ICONS[name] || ICONS.question;
  const a11y = label
    ? `role="img" aria-label="${String(label).replace(/"/g, '&quot;')}"`
    : 'aria-hidden="true"';
  return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none"
    stroke="currentColor" stroke-width="${width}" stroke-linecap="round"
    stroke-linejoin="round" ${a11y}>${body}</svg>`;
}

/** Same, as a real element. */
export function iconEl(name, opts) {
  const span = document.createElement('span');
  span.style.display = 'inline-flex';
  span.innerHTML = iconMarkup(name, opts);
  return span.firstElementChild;
}

export const categoryIcon = (slug, opts) =>
  iconMarkup(CATEGORY_ICONS[slug] || 'question', opts);
