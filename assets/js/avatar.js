/* Trivia Round — deterministic avatars, generated locally.

   The same username always produces the same character, so nothing has to be
   stored, uploaded or fetched. No third-party avatar service means no extra
   request on every leaderboard row and no usernames leaving the site.

   The characters are abstract on purpose: shapes and expressions rather than
   faces with skin tones, which avoids making a poor guess about anyone. */

const HUES = 10;

/** FNV-1a, 32-bit. Small, fast, and spreads short strings well. */
function hash(str) {
  let h = 0x811c9dc5;
  for (let i = 0; i < str.length; i += 1) {
    h ^= str.charCodeAt(i);
    h = Math.imul(h, 0x01000193);
  }
  return h >>> 0;
}

/** Pulls successive independent choices out of one hash. */
function picker(seed) {
  let h = hash(seed || 'anon');
  return (n) => {
    h = (Math.imul(h, 1664525) + 1013904223) >>> 0;
    return h % n;
  };
}

const EYES = [
  '<circle cx="31" cy="37" r="4"/><circle cx="49" cy="37" r="4"/>',
  '<path d="M26 37h10M44 37h10" stroke-width="4.5" stroke-linecap="round" fill="none"/>',
  '<path d="M26 39q5-7 10 0M44 39q5-7 10 0" stroke-width="4" stroke-linecap="round" fill="none"/>',
  '<circle cx="31" cy="36" r="5"/><circle cx="49" cy="36" r="5"/>'
    + '<circle cx="32.5" cy="34.5" r="1.8" fill="#fff" stroke="none"/>'
    + '<circle cx="50.5" cy="34.5" r="1.8" fill="#fff" stroke="none"/>',
];

const MOUTHS = [
  '<path d="M32 50q8 7 16 0" stroke-width="4" stroke-linecap="round" fill="none"/>',
  '<path d="M33 51h14" stroke-width="4" stroke-linecap="round" fill="none"/>',
  '<ellipse cx="40" cy="51" rx="6" ry="7"/>',
  '<path d="M31 48q9 10 18 0z"/>',
];

const TOPS = [
  '',
  '<path d="M40 8v7" stroke-width="4" stroke-linecap="round" fill="none"/><circle cx="40" cy="6" r="4"/>',
  '<path d="M20 19q20-14 40 0z"/>',
  '<path d="M24 17q7-9 14 0M42 17q7-9 14 0" stroke-width="4" stroke-linecap="round" fill="none"/>',
];

const SHAPES = [
  '<circle cx="40" cy="42" r="26"/>',
  '<rect x="14" y="16" width="52" height="52" rx="22"/>',
  '<rect x="14" y="16" width="52" height="52" rx="14"/>',
];

/**
 * One avatar as SVG markup. Pass the username (or any stable id) as `seed`.
 * Decorative by default — the name is almost always next to it in the markup.
 */
export function avatarSVG(seed, { size = 40, label = null } = {}) {
  const pick = picker(String(seed || 'anon'));
  const hue = `var(--h${(pick(HUES) % HUES) + 1})`;
  const shape = SHAPES[pick(SHAPES.length)];
  const eyes = EYES[pick(EYES.length)];
  const mouth = MOUTHS[pick(MOUTHS.length)];
  const top = TOPS[pick(TOPS.length)];

  const a11y = label
    ? `role="img" aria-label="${String(label).replace(/"/g, '&quot;')}"`
    : 'aria-hidden="true"';

  return `<svg viewBox="0 0 80 80" width="${size}" height="${size}" ${a11y}>
    <rect width="80" height="80" rx="40" fill="${hue}"/>
    <g fill="#FFFFFF" fill-opacity="0.94" stroke="none">${shape}</g>
    <g fill="${hue}" stroke="${hue}">${top}${eyes}${mouth}</g>
  </svg>`;
}

/** The same avatar as an element, already carrying the .avatar class. */
export function avatarEl(seed, opts = {}) {
  const span = document.createElement('span');
  span.className = 'avatar avatar--art';
  span.style.width = `${opts.size ?? 40}px`;
  span.style.height = `${opts.size ?? 40}px`;
  span.innerHTML = avatarSVG(seed, opts);
  return span;
}
