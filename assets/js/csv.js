/* A small RFC 4180 CSV reader.
   Handles quoted fields, embedded commas, embedded newlines, escaped "" and
   both CRLF and LF. Written out rather than pulled from a CDN so the import
   path has no third-party code in it. */

export function parseCSV(text) {
  const rows = [];
  let row = [];
  let field = '';
  let inQuotes = false;
  let i = 0;

  // Strip a UTF-8 byte order mark, which Excel loves to add.
  if (text.charCodeAt(0) === 0xfeff) text = text.slice(1);

  while (i < text.length) {
    const c = text[i];

    if (inQuotes) {
      if (c === '"') {
        if (text[i + 1] === '"') { field += '"'; i += 2; continue; }
        inQuotes = false; i += 1; continue;
      }
      field += c; i += 1; continue;
    }

    if (c === '"') { inQuotes = true; i += 1; continue; }
    if (c === ',') { row.push(field); field = ''; i += 1; continue; }

    if (c === '\r' || c === '\n') {
      if (c === '\r' && text[i + 1] === '\n') i += 1;
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
      i += 1;
      continue;
    }

    field += c;
    i += 1;
  }

  if (field !== '' || row.length) {
    row.push(field);
    rows.push(row);
  }

  return rows.filter((r) => r.some((cell) => cell.trim() !== ''));
}

/** First row is the header. Returns objects keyed by lower-cased header name. */
export function parseCSVObjects(text) {
  const rows = parseCSV(text);
  if (!rows.length) return { headers: [], items: [] };

  const headers = rows[0].map((h) => h.trim().toLowerCase().replace(/\s+/g, '_'));
  const items = rows.slice(1).map((r) => {
    const o = {};
    headers.forEach((h, i) => { o[h] = (r[i] ?? '').trim(); });
    return o;
  });
  return { headers, items };
}

/**
 * Turns one CSV row into the shape admin_save_question expects.
 *
 * Two header styles are accepted, because the question bank is written in one
 * and the admin template was written in the other:
 *
 *   question / answer      the answer is the correct option's own text
 *   prompt   / correct     the answer is a letter A-D or an index 0-3
 *
 * A row may also carry `country` (a plain country name, or blank for a global
 * question) and `verified`, which is the writer's own note and is not stored.
 *
 * Unlike the single-question editor, a CSV row with no `status` column is
 * imported as `live`. A bank is loaded to be played; questions that should
 * wait are marked `draft` in the file, or held back with the status selector
 * on the import tab.
 */
export function rowToQuestion(o) {
  const options = [o.option_a, o.option_b, o.option_c, o.option_d]
    .map((v) => (v ?? '').trim())
    .filter((v) => v !== '');

  const answer = (o.answer ?? '').trim();
  const raw = (o.correct ?? '').trim().toUpperCase();

  let correct_index = NaN;
  if (/^[ABCD]$/.test(raw)) {
    correct_index = 'ABCD'.indexOf(raw);
  } else if (/^[0-3]$/.test(raw)) {
    correct_index = Number(raw);
  } else if (answer) {
    correct_index = options.indexOf(answer);
    if (correct_index < 0) {
      // Casing and stray inner spacing are the usual causes, not a real mismatch.
      const norm = (s) => s.toLowerCase().replace(/\s+/g, ' ');
      correct_index = options.findIndex((v) => norm(v) === norm(answer));
    }
  }

  return {
    category: (o.category ?? '').trim(),
    difficulty: (o.difficulty ?? 'medium').trim().toLowerCase() || 'medium',
    prompt: (o.prompt ?? o.question ?? '').trim(),
    options,
    correct_index,
    answer,
    explanation: (o.explanation ?? '').trim(),
    country: (o.country ?? '').trim(),
    source_url: (o.source_url ?? '').trim(),
    status: (o.status ?? 'live').trim().toLowerCase() || 'live',
    tags: (o.tags ?? '')
      .split(';')
      .map((t) => t.trim().toLowerCase().replace(/\s+/g, '-'))
      .filter(Boolean),
  };
}

/** Local checks, so obvious mistakes are caught before any network call. */
export function validateQuestion(q) {
  if (!q.prompt) return 'Question text is empty';
  if (!q.category) return 'Category is empty';
  if (q.options.length < 2) return 'Needs at least 2 options';
  if (q.options.length > 4) return 'More than 4 options';
  if (new Set(q.options).size !== q.options.length) return 'Two options are the same';
  if (!Number.isInteger(q.correct_index) || q.correct_index < 0) {
    return q.answer
      ? `The answer "${q.answer}" is not one of the options`
      : 'Correct option must be A-D or 0-3, or give an answer column';
  }
  if (q.correct_index >= q.options.length) return `Correct option is outside the ${q.options.length} given`;
  if (!['easy', 'medium', 'hard'].includes(q.difficulty)) return `Unknown difficulty "${q.difficulty}"`;
  if (!['draft', 'live', 'retired'].includes(q.status)) return `Unknown status "${q.status}"`;
  if (q.country.length > 60) return 'Country name looks wrong (over 60 characters)';
  return null;
}
