/* Trivia Round — original artwork.
   A mascot built from the logo's open ring, plus spot illustrations for the
   empty states. All drawn here rather than imported, so there is nothing to
   license and nothing to redistribute.

   Everything paints from the theme's CSS variables, so a single drawing works
   in light and dark and picks up whatever hue its container sets. */

const P = 'var(--hue, var(--h1))';   /* primary line */
const S = 'var(--hue-soft, var(--h1-soft))'; /* tint fill */
const N = 'var(--surface-3)';        /* neutral block */
const M = 'var(--muted)';            /* secondary line */

/* ------------------------------------------------------------- mascot */

const FACES = {
  /* resting */
  idle: `
    <circle cx="50" cy="56" r="5" fill="${P}"/>
    <circle cx="70" cy="56" r="5" fill="${P}"/>
    <path d="M51 70q9 7 18 0" stroke="${P}" stroke-width="4" stroke-linecap="round" fill="none"/>`,
  /* got it right */
  happy: `
    <path d="M44 57q6-7 12 0" stroke="${P}" stroke-width="4" stroke-linecap="round" fill="none"/>
    <path d="M64 57q6-7 12 0" stroke="${P}" stroke-width="4" stroke-linecap="round" fill="none"/>
    <path d="M48 68q12 12 24 0z" fill="${P}"/>`,
  /* mid question */
  think: `
    <circle cx="50" cy="56" r="5" fill="${P}"/>
    <path d="M65 56h10" stroke="${P}" stroke-width="4" stroke-linecap="round"/>
    <circle cx="60" cy="72" r="4" fill="none" stroke="${P}" stroke-width="3.5"/>`,
  /* got it wrong */
  sad: `
    <circle cx="50" cy="58" r="5" fill="${P}"/>
    <circle cx="70" cy="58" r="5" fill="${P}"/>
    <path d="M51 74q9-7 18 0" stroke="${P}" stroke-width="4" stroke-linecap="round" fill="none"/>`,
  /* round complete */
  cheer: `
    <path d="M44 56q6-7 12 0" stroke="${P}" stroke-width="4" stroke-linecap="round" fill="none"/>
    <path d="M64 56q6-7 12 0" stroke="${P}" stroke-width="4" stroke-linecap="round" fill="none"/>
    <ellipse cx="60" cy="72" rx="9" ry="11" fill="${P}"/>`,
};

/**
 * The mascot. `mood` is one of idle, happy, think, sad, cheer.
 * Set a .hue-N class on the parent to recolour the whole thing.
 */
export function mascot(mood = 'idle', { size = 120, label = null } = {}) {
  const face = FACES[mood] || FACES.idle;
  const a11y = label
    ? `role="img" aria-label="${String(label).replace(/"/g, '&quot;')}"`
    : 'aria-hidden="true"';

  /* Only the cheer pose gets arms — at rest they collide with the ring. */
  const arms =
    mood === 'cheer'
      ? `<path d="M26 44L11 30M94 44l15-14" stroke="${P}" stroke-width="6" stroke-linecap="round"/>`
      : '';

  const extras =
    mood === 'think'
      ? `<path d="M88 26a7 7 0 1112 6c-2.6 2.2-5 3.2-5 6.4" stroke="${P}" stroke-width="4.5"
           stroke-linecap="round" fill="none"/><circle cx="95" cy="46" r="2.6" fill="${P}"/>`
      : mood === 'cheer' || mood === 'happy'
      ? `<path d="M100 22l2.6 7 7 2.6-7 2.6-2.6 7-2.6-7-7-2.6 7-2.6zM18 26l1.7 4.6 4.6 1.7-4.6 1.7L18 38.6l-1.7-4.6L11.7 32l4.6-1.7z"
           fill="${P}" opacity="0.65"/>`
      : '';

  return `<svg viewBox="0 0 120 136" width="${size}" height="${(size * 136) / 120}"
    fill="none" ${a11y}>
    <!-- it sits on something, which is most of what reads as volume -->
    <ellipse cx="60" cy="126" rx="33" ry="6.5" fill="${P}" opacity="0.15"/>

    <!-- the logo ring, opened up, as a shell -->
    <circle cx="60" cy="62" r="50" stroke="${P}" stroke-width="6" stroke-linecap="round"
            stroke-dasharray="220 94" transform="rotate(-62 60 62)" opacity="0.42"/>
    ${arms}

    <circle cx="60" cy="62" r="38" fill="${S}" stroke="${P}" stroke-width="4"/>
    <!-- grounded underside and a lit top-left, so the body is a sphere -->
    <path d="M23 68a37 37 0 0074 0 37 37 0 01-74 0z" fill="${P}" opacity="0.10"/>
    <ellipse cx="47" cy="45" rx="14" ry="9" fill="#FFFFFF" opacity="0.38"
             transform="rotate(-24 47 45)"/>

    ${face}
    ${extras}
  </svg>`;
}

/* ------------------------------------------------- spot illustrations */

/** Nobody on the board yet: an empty podium. */
export function emptyBoard(size = 200) {
  return `<svg viewBox="0 0 240 150" width="${size}" height="${(size * 150) / 240}"
    fill="none" aria-hidden="true">
    <circle cx="120" cy="34" r="15" fill="none" stroke="${P}" stroke-width="3.5"
            stroke-dasharray="5 6"/>
    <circle cx="66" cy="54" r="12" fill="none" stroke="${M}" stroke-width="3"
            stroke-dasharray="5 6"/>
    <circle cx="174" cy="58" r="12" fill="none" stroke="${M}" stroke-width="3"
            stroke-dasharray="5 6"/>
    <rect x="92" y="60" width="56" height="74" rx="8" fill="${S}" stroke="${P}" stroke-width="3.5"/>
    <rect x="30" y="80" width="56" height="54" rx="8" fill="${N}"/>
    <rect x="154" y="90" width="56" height="44" rx="8" fill="${N}"/>
    <path d="M120 86v18M115 90l5-4M113 104h14" stroke="${P}" stroke-width="3.5"
          stroke-linecap="round" stroke-linejoin="round"/>
    <path d="M18 134h204" stroke="${M}" stroke-width="3" stroke-linecap="round" opacity="0.5"/>
  </svg>`;
}

/** Nothing in the archive yet: a short stack of past rounds. */
export function emptyArchive(size = 200) {
  return `<svg viewBox="0 0 240 150" width="${size}" height="${(size * 150) / 240}"
    fill="none" aria-hidden="true">
    <rect x="52" y="30" width="136" height="36" rx="10" fill="${N}"/>
    <rect x="40" y="56" width="160" height="40" rx="11" fill="${N}"/>
    <rect x="28" y="84" width="184" height="46" rx="12" fill="${S}" stroke="${P}" stroke-width="3.5"/>
    <circle cx="60" cy="107" r="13" fill="none" stroke="${P}" stroke-width="3.5"/>
    <path d="M60 100v7.5l4.5 3" stroke="${P}" stroke-width="3.2" stroke-linecap="round"/>
    <path d="M88 101h86M88 113h54" stroke="${P}" stroke-width="3.5" stroke-linecap="round"
          opacity="0.55"/>
  </svg>`;
}

/** Round finished: trophy and confetti. */
export function roundComplete(size = 200) {
  return `<svg viewBox="0 0 240 150" width="${size}" height="${(size * 150) / 240}"
    fill="none" aria-hidden="true">
    <path d="M94 28h52v34a26 26 0 01-52 0z" fill="${S}" stroke="${P}" stroke-width="4"/>
    <path d="M94 36H78a16 16 0 0017 16M146 36h16a16 16 0 01-17 16"
          stroke="${P}" stroke-width="4" stroke-linecap="round"/>
    <path d="M120 88v16" stroke="${P}" stroke-width="4" stroke-linecap="round"/>
    <path d="M104 104h32a10 10 0 0110 10v8h-52v-8a10 10 0 0110-10z"
          fill="${N}" stroke="${P}" stroke-width="4"/>
    <circle cx="48" cy="44" r="5" fill="var(--h3)"/>
    <circle cx="196" cy="58" r="5" fill="var(--h4)"/>
    <circle cx="66" cy="96" r="4" fill="var(--h7)"/>
    <circle cx="182" cy="106" r="4" fill="var(--h2)"/>
    <path d="M38 76l6 6M202 30l6 6" stroke="var(--h5)" stroke-width="4" stroke-linecap="round"/>
  </svg>`;
}

/** No questions to serve: an empty card. */
export function noQuestions(size = 200) {
  return `<svg viewBox="0 0 240 150" width="${size}" height="${(size * 150) / 240}"
    fill="none" aria-hidden="true">
    <rect x="46" y="24" width="148" height="100" rx="14" fill="${S}" stroke="${P}"
          stroke-width="3.5" stroke-dasharray="10 8"/>
    <path d="M104 62a16 16 0 1127 12c-6.4 5.4-13 8-13 16" stroke="${P}" stroke-width="5"
          stroke-linecap="round" fill="none"/>
    <circle cx="118" cy="104" r="4" fill="${P}"/>
  </svg>`;
}

export const SCENES = {
  'empty-board': emptyBoard,
  'empty-archive': emptyArchive,
  'round-complete': roundComplete,
  'no-questions': noQuestions,
};

/** Drop a scene (or the mascot) into a container as an illustration block. */
export function scene(name, size) {
  const fn = SCENES[name];
  return fn ? fn(size) : mascot('idle', { size: size ?? 120 });
}
