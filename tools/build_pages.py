#!/usr/bin/env python3
"""Generate the indexable pages for Trivia Round.

The app itself is client-rendered, which Google handles poorly and which gives
crawlers nothing to chew on. This writes real HTML files, with the questions and
answers already in the markup, for:

    c/<category>.html   one page per category
    r/<YYYY-MM-DD>.html one page per past daily round
    sitemap.xml         everything above plus the hand-written pages

It only ever publishes questions that have already appeared in a daily round on
an earlier date — that rule lives in the database, in published_question_ids(),
so this script cannot leak today's answers even if it tried.

Usage (PowerShell):

    $env:SUPABASE_URL = "https://abcdefgh.supabase.co"
    $env:SUPABASE_SERVICE_KEY = "<service_role key>"
    python tools/build_pages.py --site-url https://you.github.io/trivia-round

The service key is read from the environment and never written to disk. Run it
from the repository root, then commit the generated files.
"""

from __future__ import annotations

import argparse
import html
import json
import os
import sys
import urllib.error
import urllib.request
from datetime import date, datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TIMEOUT = 30


# --------------------------------------------------------------- transport

def rpc(base_url: str, key: str, name: str, payload: dict | None = None):
    """Call a Postgres function through PostgREST."""
    url = f"{base_url.rstrip('/')}/rest/v1/rpc/{name}"
    body = json.dumps(payload or {}).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=body,
        method="POST",
        headers={
            "apikey": key,
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", "replace")[:400]
        raise SystemExit(f"{name} failed: HTTP {exc.code} {detail}") from exc
    except urllib.error.URLError as exc:
        raise SystemExit(f"{name} failed: {exc.reason}") from exc


# ------------------------------------------------------------------ markup

def layout(*, title, description, canonical, base, body, extra_head="") -> str:
    """One page. `base` is the prefix back to the site root ('' or '../')."""
    return f"""<!doctype html>
<html lang="en" data-theme="light">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)}</title>
<meta name="description" content="{html.escape(description)}">
<link rel="canonical" href="{html.escape(canonical)}">
<meta property="og:title" content="{html.escape(title)}">
<meta property="og:description" content="{html.escape(description)}">
<meta property="og:type" content="article">
<meta name="theme-color" content="#0E0D16" media="(prefers-color-scheme: dark)">
<meta name="theme-color" content="#F5F4FA" media="(prefers-color-scheme: light)">
<link rel="icon" href="{base}assets/img/icon.svg" type="image/svg+xml">
<link rel="manifest" href="{base}manifest.webmanifest">
<link rel="apple-touch-icon" href="{base}assets/img/apple-touch-icon.png">
<meta name="apple-mobile-web-app-title" content="Trivia Round">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="mobile-web-app-capable" content="yes">
<script>
  (function () {{
    try {{
      var t = localStorage.getItem('tr-theme');
      document.documentElement.setAttribute('data-theme',
        t === 'light' || t === 'dark' ? t
          : (window.matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark'));
    }} catch (e) {{}}
  }})();
</script>
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
<link rel="stylesheet" href="{base}assets/css/theme.css?v=12">
<link rel="stylesheet" href="{base}assets/css/app.css?v=12">
{extra_head}
</head>
<body>
<div class="shell">

  <nav class="nav">
    <a class="brand" href="{base}index.html">
      <span class="brand__mark">
        <svg width="21" height="21" viewBox="0 0 24 24" role="img" aria-label="Trivia Round">
          <circle cx="12" cy="12" r="8.5" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-dasharray="36 14" transform="rotate(-62 12 12)"/>
          <circle cx="12" cy="12" r="2.6" fill="currentColor"/>
        </svg>
      </span>
      <span class="brand__name">Trivia Round</span>
    </a>
    <div class="nav__links">
      <a href="{base}index.html">Home</a>
      <a href="{base}play.html?mode=free">Play</a>
      <a href="{base}categories.html">Categories</a>
      <a href="{base}rankings.html">Rankings</a>
      <a href="{base}match.html">Match</a>
    </div>
    <div class="nav__end">
      <button type="button" class="icon-btn" data-theme-toggle aria-label="Switch theme"></button>
      <a class="user-pill" id="account" href="{base}index.html">
        <span class="avatar" id="avatar" aria-hidden="true">?</span>
        <span id="account-name">Sign In</span>
      </a>
    </div>
  </nav>

{body}

  <footer class="foot">
    <span>Trivia Round</span>
    <span style="display:flex;gap:22px;flex-wrap:wrap">
      <a href="{base}about.html">About</a>
      <a href="{base}categories.html">Categories</a>
      <a href="{base}archive.html">Daily Archive</a>
      <a href="{base}report.html">Report a Question</a>
    </span>
  </footer>
</div>
<script type="module" src="{base}assets/js/theme.js"></script>
</body>
</html>
"""


def qa_block(q: dict) -> str:
    opts = []
    for i, text in enumerate(q.get("options") or []):
        right = i == q.get("correct_index")
        cls = "qa__opt qa__opt--right" if right else "qa__opt"
        label = f"{html.escape(str(text))} ✓" if right else html.escape(str(text))
        opts.append(f'<li class="{cls}">{label}</li>')

    why = ""
    if q.get("explanation"):
        why = f'<p class="qa__why">{html.escape(q["explanation"])}</p>'

    meta = " · ".join(
        [m for m in [q.get("category")] + list(q.get("tags") or []) if m]
    )

    return f"""      <article class="qa">
        <h3 class="qa__prompt">{html.escape(q.get('prompt', ''))}</h3>
        <ul class="qa__opts">{''.join(opts)}</ul>
        {why}
        <p class="qa__why" style="margin-top:8px;font-size:12px;opacity:.8">{html.escape(meta)}</p>
      </article>"""


def faq_jsonld(questions: list[dict]) -> str:
    """FAQPage structured data. Trivia Q&A is exactly what this schema is for."""
    items = []
    for q in questions[:50]:
        options = q.get("options") or []
        idx = q.get("correct_index")
        if not isinstance(idx, int) or idx >= len(options):
            continue
        answer = str(options[idx])
        if q.get("explanation"):
            answer = f"{answer}. {q['explanation']}"
        items.append(
            {
                "@type": "Question",
                "name": q.get("prompt", ""),
                "acceptedAnswer": {"@type": "Answer", "text": answer},
            }
        )
    if not items:
        return ""
    data = {"@context": "https://schema.org", "@type": "FAQPage", "mainEntity": items}
    return (
        '<script type="application/ld+json">'
        + json.dumps(data, ensure_ascii=False)
        + "</script>"
    )


# ------------------------------------------------------------------ pages

def build_category(base_url, key, site_url, cat) -> tuple[str, str] | None:
    slug = cat["slug"]
    data = rpc(base_url, key, "category_page", {"p_slug": slug, "p_limit": 150})
    questions = data.get("questions") or []
    if not questions:
        print(f"  skip {slug}: no published questions yet")
        return None

    name = data["name"]
    canonical = f"{site_url}/c/{slug}.html"
    body = f"""  <header class="pagehead">
    <div>
      <p class="pagehead__eyebrow">Category</p>
      <h1 class="pagehead__title">{html.escape(name)} Trivia Questions</h1>
    </div>
    <span class="rule" aria-hidden="true"></span>
    <div class="sidenote">
      <span class="sidenote__title">{len(questions)} Questions</span>
      <span class="sidenote__meta">{data.get('live_count', 0)} in rotation</span>
    </div>
    <div class="actions">
      <a class="btn btn--primary" href="../play.html?mode=free&amp;category={html.escape(slug)}">Play This Category</a>
    </div>
  </header>

  <section class="card card--pad">
    <div class="card__head">
      <span class="card__title">Questions and answers</span>
      <span class="card__meta">Already used in a daily round</span>
    </div>
{chr(10).join(qa_block(q) for q in questions)}
  </section>
"""
    page = layout(
        title=f"{name} Trivia Questions and Answers — Trivia Round",
        description=(
            f"{len(questions)} {name.lower()} trivia questions with answers and "
            f"explanations, taken from past Trivia Round daily rounds."
        ),
        canonical=canonical,
        base="../",
        body=body,
        extra_head=faq_jsonld(questions),
    )
    return (f"c/{slug}.html", page)


def build_round(base_url, key, site_url, play_date: str) -> tuple[str, str] | None:
    data = rpc(base_url, key, "archive_round", {"p_date": play_date})
    questions = data.get("questions") or []
    if not questions:
        return None

    pretty = datetime.strptime(play_date, "%Y-%m-%d").strftime("%d %B %Y").lstrip("0")
    leaders = data.get("leaders") or []

    board = ""
    if leaders:
        rows = "".join(
            f'<li><span class="rank__n rank__n--{i + 1}">{i + 1}</span>'
            f'<span class="rank__name">{html.escape(l["username"])}</span>'
            f'<span class="rank__score">{l["score"]}</span></li>'
            for i, l in enumerate(leaders)
        )
        board = f"""
      <aside class="split__side">
        <section class="card card--pad">
          <div class="card__head" style="margin-bottom:6px">
            <span class="card__title">Top that day</span>
          </div>
          <ol class="ranks">{rows}</ol>
        </section>
      </aside>"""

    body = f"""  <header class="pagehead">
    <div>
      <p class="pagehead__eyebrow">Daily round</p>
      <h1 class="pagehead__title">{html.escape(pretty)}</h1>
    </div>
    <span class="rule" aria-hidden="true"></span>
    <div class="sidenote">
      <span class="sidenote__title">{len(questions)} Questions</span>
      <span class="sidenote__meta">{len(leaders)} on the board</span>
    </div>
    <div class="actions">
      <a class="btn" href="../archive.html">All Rounds</a>
      <a class="btn btn--primary" href="../play.html?mode=daily">Play Today</a>
    </div>
  </header>

  <div class="split">
    <section class="card card--pad split__main">
      <div class="card__head">
        <span class="card__title">Questions and answers</span>
      </div>
{chr(10).join(qa_block(q) for q in questions)}
    </section>{board}
  </div>
"""
    page = layout(
        title=f"Trivia Round, {pretty} — All Ten Questions and Answers",
        description=(
            f"Every question from the Trivia Round daily on {pretty}, "
            f"with the answers and explanations."
        ),
        canonical=f"{site_url}/r/{play_date}.html",
        base="../",
        body=body,
        extra_head=faq_jsonld(questions),
    )
    return (f"r/{play_date}.html", page)


def build_sitemap(site_url: str, paths: list[str]) -> str:
    today = date.today().isoformat()
    urls = "".join(
        f"  <url><loc>{html.escape(site_url)}/{html.escape(p)}</loc>"
        f"<lastmod>{today}</lastmod></url>\n"
        for p in paths
    )
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
        f"{urls}</urlset>\n"
    )


# ------------------------------------------------------------------- main

def main() -> int:
    ap = argparse.ArgumentParser(description="Generate Trivia Round's indexable pages.")
    ap.add_argument("--site-url", required=True,
                    help="Public site root, no trailing slash, e.g. https://you.github.io/trivia-round")
    ap.add_argument("--days", type=int, default=180, help="How many past rounds to build")
    ap.add_argument("--dry-run", action="store_true", help="Report what would change, write nothing")
    args = ap.parse_args()

    base_url = os.environ.get("SUPABASE_URL", "").strip()
    key = os.environ.get("SUPABASE_SERVICE_KEY", "").strip()
    if not base_url or not key:
        print("Set SUPABASE_URL and SUPABASE_SERVICE_KEY in the environment first.",
              file=sys.stderr)
        return 2

    site_url = args.site_url.rstrip("/")
    written: list[tuple[str, str]] = []

    print("Categories")
    for cat in rpc(base_url, key, "category_counts"):
        made = build_category(base_url, key, site_url, cat)
        if made:
            written.append(made)
            print(f"  c/{cat['slug']}.html")

    print("Past rounds")
    for row in rpc(base_url, key, "archive_dates", {"p_limit": args.days}):
        made = build_round(base_url, key, site_url, row["play_date"])
        if made:
            written.append(made)
            print(f"  r/{row['play_date']}.html")

    static_pages = ["", "about.html", "categories.html", "archive.html", "rankings.html", "match.html"]
    sitemap = build_sitemap(site_url, static_pages + [p for p, _ in written])
    written.append(("sitemap.xml", sitemap))

    if args.dry_run:
        print(f"\nDry run: {len(written)} files would be written.")
        return 0

    for rel, content in written:
        path = ROOT / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")

    stamp = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    print(f"\nWrote {len(written)} files at {stamp}. Commit them to publish.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
