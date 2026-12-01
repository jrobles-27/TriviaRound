#!/usr/bin/env python3
"""Load a question-bank CSV straight into Supabase.

The admin panel's import tab is the right tool for a few hundred rows. For a
few thousand it means holding a browser tab open through a long chain of
requests, so this does the same job from the command line.

It does NOT go through admin_import_questions. That function gates on
is_admin(), which reads auth.uid(), and a service_role key has no user — so
the gate would reject it. Instead it writes to the questions table directly
through PostgREST, which the service_role key is allowed to do because it
bypasses row-level security. That is also why this is the one script that
needs the service key, and why the key is read from the environment and never
written to disk.

    $env:SUPABASE_URL = "https://abcdefgh.supabase.co"
    $env:SUPABASE_SERVICE_KEY = "<service_role key>"
    python tools/import_questions.py data/data-bank-set1.csv --dry-run
    python tools/import_questions.py data/data-bank-set1.csv

Columns, in either style:

    question / answer   the answer is the correct option's own text
    prompt   / correct  the answer is a letter A-D or an index 0-3

plus option_a..option_d, explanation, category, country, difficulty, and
optionally source_url and status. Anything else in the file, `verified` for
instance, is read and ignored.
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import re
import sys
import urllib.error
import urllib.request
from collections import Counter, defaultdict
from pathlib import Path

TIMEOUT = 120
DIFFICULTIES = {"easy", "medium", "hard"}
STATUSES = {"draft", "live", "retired"}

# An option a spreadsheet has turned into a date: "05-Jun" where 5/6 was
# meant, "Jan-13" where the denominator was too big to be a month, or
# "05/07/2005" where the answer was 5-7-5.
_MON = "Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec"
DATE_SHAPED = re.compile(
    rf"^(?:\d{{1,2}}-(?:{_MON})|(?:{_MON})-\d{{1,2}}|\d{{1,2}}/\d{{1,2}}/\d{{2,4}})$"
)

STOP = set(
    "a an the of in on at to for from which what who whose when where is are was were "
    "does do did by with as and or its it this that these those how many much named "
    "called known be been first most".split()
)


# ----------------------------------------------------------------- transport


def request(url: str, key: str, method: str = "GET", payload=None, extra_headers=None):
    body = json.dumps(payload).encode("utf-8") if payload is not None else None
    headers = {
        "apikey": key,
        "Authorization": f"Bearer {key}",
        "Content-Type": "application/json",
        "Accept": "application/json",
    }
    headers.update(extra_headers or {})

    req = urllib.request.Request(url, data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            text = resp.read().decode("utf-8")
            return json.loads(text) if text.strip() else None
    except urllib.error.HTTPError as err:
        detail = err.read().decode("utf-8", "replace")[:600]
        raise SystemExit(f"\n{method} {url}\nHTTP {err.code}: {detail}") from None
    except urllib.error.URLError as err:
        raise SystemExit(f"\nCould not reach {url}: {err.reason}") from None


# -------------------------------------------------------------------- rows


def read_rows(path: Path) -> list[dict]:
    with path.open(encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def to_question(raw: dict) -> tuple[dict | None, str | None]:
    """One CSV row to one questions row, or a reason it cannot be used."""
    get = lambda k: (raw.get(k) or "").strip()  # noqa: E731

    options = [get(k) for k in ("option_a", "option_b", "option_c", "option_d")]
    options = [o for o in options if o]
    prompt = get("prompt") or get("question")
    answer = get("answer")
    correct = get("correct").upper()

    if not prompt:
        return None, "no question text"
    if len(options) < 2:
        return None, "fewer than 2 options"
    if len(options) > 4:
        return None, "more than 4 options"
    if len(set(options)) != len(options):
        return None, "two options are the same"

    if correct in ("A", "B", "C", "D"):
        index = "ABCD".index(correct)
    elif correct in ("0", "1", "2", "3"):
        index = int(correct)
    elif answer:
        if answer in options:
            index = options.index(answer)
        else:
            folded = [o.lower().split() for o in options]
            want = answer.lower().split()
            index = folded.index(want) if want in folded else -1
        if index < 0:
            return None, f'answer "{answer[:40]}" is not one of the options'
    else:
        return None, "no answer and no correct column"

    if index >= len(options):
        return None, "correct option is outside the options given"

    difficulty = get("difficulty").lower() or "medium"
    if difficulty not in DIFFICULTIES:
        return None, f'unknown difficulty "{difficulty}"'

    status = get("status").lower() or "live"
    if status not in STATUSES:
        return None, f'unknown status "{status}"'

    return {
        "category": get("category").lower(),
        "difficulty": difficulty,
        "prompt": prompt,
        "options": options,
        "correct_index": index,
        "explanation": get("explanation") or None,
        "source_url": get("source_url") or None,
        "country": get("country") or None,
        "status": status,
    }, None


def fetch_secret_key(ref: str, pat: str) -> str:
    """The project's service_role / secret key, via the Management API.

    Saves having a second long-lived secret sitting in the environment. It is
    held in memory for this run only.
    """
    url = f"https://api.supabase.com/v1/projects/{ref}/api-keys?reveal=true"
    req = urllib.request.Request(
        url, headers={"Authorization": f"Bearer {pat}", "Accept": "application/json"}
    )
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            keys = json.loads(resp.read().decode("utf-8"))
    except (urllib.error.HTTPError, urllib.error.URLError):
        return ""

    # Prefer the modern secret key, fall back to the legacy service_role JWT.
    for wanted in ("secret", "service_role"):
        for k in keys:
            if (k.get("type") == wanted) or ((k.get("name") or "").lower() == wanted):
                found = k.get("api_key") or k.get("secret") or k.get("key")
                if found:
                    return found
    return ""


def signature(prompt: str) -> frozenset:
    return frozenset(w for w in re.findall(r"[a-z0-9]+", prompt.lower()) if w not in STOP)


def find_duplicates(rows: list[dict], threshold: float) -> list[tuple[int, int]]:
    """Pairs that ask the same thing and have the same answer.

    Same wording with a different answer is a real pair of questions — "liquid
    to gas" and "gas to liquid" — so the answer has to match too.
    """
    sigs = [signature(r["prompt"]) for r in rows]
    index: dict[str, list[int]] = defaultdict(list)
    for i, sig in enumerate(sigs):
        for word in sig:
            index[word].append(i)

    pairs: list[tuple[int, int]] = []
    for i, sig in enumerate(sigs):
        if len(sig) < 3:
            continue
        shared: Counter = Counter()
        for word in sig:
            if len(index[word]) > 400:  # a word in everything tells us nothing
                continue
            for j in index[word]:
                if j > i:
                    shared[j] += 1
        answer_i = rows[i]["options"][rows[i]["correct_index"]].lower()
        for j, n in shared.items():
            if n < 3:
                continue
            if n / len(sig | sigs[j]) < threshold:
                continue
            if rows[j]["options"][rows[j]["correct_index"]].lower() == answer_i:
                pairs.append((i, j))
    return pairs


# -------------------------------------------------------------------- main


def main() -> int:
    ap = argparse.ArgumentParser(description="Load a question CSV into Supabase.")
    ap.add_argument("csv_path", type=Path)
    ap.add_argument("--status", choices=sorted(STATUSES),
                    help="Override the status of every row (default: what the row says, else live)")
    ap.add_argument("--batch", type=int, default=250, help="Rows per request (default 250)")
    ap.add_argument("--dry-run", action="store_true", help="Check and report, write nothing")
    ap.add_argument("--keep-duplicates", action="store_true",
                    help="Import near-identical questions instead of skipping them")
    ap.add_argument("--duplicate-threshold", type=float, default=0.72)
    ap.add_argument("--dupes-out", type=Path,
                    help="Write every near-duplicate pair to this CSV for review")
    args = ap.parse_args()

    ref = (os.environ.get("SUPABASE_PROJECT_REF") or "").strip()
    base = (os.environ.get("SUPABASE_URL") or "").rstrip("/")
    if not base and ref:
        base = f"https://{ref}.supabase.co"

    key = os.environ.get("SUPABASE_SERVICE_KEY") or ""
    if not key and ref and os.environ.get("SUPABASE_PAT"):
        # No service key set, but a management token can fetch one. It stays in
        # this process — never printed, never written down.
        key = fetch_secret_key(ref, os.environ["SUPABASE_PAT"].strip())
        if key:
            print("Using the project's secret key, fetched with SUPABASE_PAT.")

    if not args.dry_run and (not base or not key):
        print("Set SUPABASE_URL and SUPABASE_SERVICE_KEY, or SUPABASE_PROJECT_REF and "
              "SUPABASE_PAT. See the docstring.", file=sys.stderr)
        return 2
    if not args.csv_path.exists():
        print(f"No such file: {args.csv_path}", file=sys.stderr)
        return 2

    raw_rows = read_rows(args.csv_path)
    print(f"{args.csv_path}: {len(raw_rows)} rows")

    good: list[dict] = []
    rejected: list[tuple[int, str]] = []
    for n, raw in enumerate(raw_rows, start=2):
        q, problem = to_question(raw)
        if problem:
            rejected.append((n, problem))
        else:
            if args.status:
                q["status"] = args.status
            q["_line"] = n  # for the duplicate report; stripped before sending
            good.append(q)

    if rejected:
        print(f"\n{len(rejected)} rows cannot be imported:")
        for n, why in rejected[:20]:
            print(f"   line {n}: {why}")
        if len(rejected) > 20:
            print(f"   …and {len(rejected) - 20} more")

    # A spreadsheet reads a bare fraction as a date, so "5/6" arrives as
    # "05-Jun" and a maths question offers four dates as its answers. These
    # are not rejected — "Jun-12" is a real answer to a question about a
    # holiday — but nobody spots them in a file of five thousand rows.
    suspect = [(q["_line"], q["prompt"], o)
               for q in good for o in q["options"] if DATE_SHAPED.match(o)]
    if suspect:
        print(f"\n{len(suspect)} options look like a spreadsheet turned them "
              "into dates. If one was meant to be a fraction, 05-Jun is 5/6:")
        for n, prompt, o in suspect[:20]:
            print(f"   line {n}: {o!r}  in  {prompt[:60]}")
        if len(suspect) > 20:
            print(f"   …and {len(suspect) - 20} more")

    # The same spreadsheet reads True and False as booleans and writes them
    # back in capitals. This bank answers that shape with Yes and No.
    shouting = [q["_line"] for q in good
                if {o.strip() for o in q["options"]} == {"TRUE", "FALSE"}]
    if shouting:
        print(f"\n{len(shouting)} rows answer TRUE / FALSE in capitals, which "
              "is what a spreadsheet does to True and False.")
        print("   lines: " + ", ".join(str(n) for n in shouting[:25])
              + (" …" if len(shouting) > 25 else ""))

    # Near-identical questions
    skipped_dupes = 0
    pairs = find_duplicates(good, args.duplicate_threshold) if (
        not args.keep_duplicates or args.dupes_out) else []

    if args.dupes_out:
        with args.dupes_out.open("w", encoding="utf-8", newline="") as f:
            w = csv.writer(f)
            w.writerow(["kept_line", "kept_question", "skipped_line",
                        "skipped_question", "shared_answer", "category"])
            for i, j in pairs:
                w.writerow([good[i]["_line"], good[i]["prompt"],
                            good[j]["_line"], good[j]["prompt"],
                            good[i]["options"][good[i]["correct_index"]],
                            good[i]["category"]])
        print(f"\nWrote {len(pairs)} near-duplicate pairs to {args.dupes_out}")

    if not args.keep_duplicates:
        drop = set()
        for i, j in pairs:
            if i not in drop:
                drop.add(j)  # keep the earlier one
        if drop:
            print(f"\nSkipping {len(drop)} near-identical questions. First few:")
            for i, j in pairs[:8]:
                print(f"   keep: {good[i]['prompt']}")
                print(f"   skip: {good[j]['prompt']}")
            good = [q for n, q in enumerate(good) if n not in drop]
            skipped_dupes = len(drop)

    by_status = Counter(q["status"] for q in good)
    print(f"\n{len(good)} rows ready  ({dict(by_status)})")
    print("by category:", dict(Counter(q["category"] for q in good).most_common()))

    if args.dry_run:
        print("\nDry run, nothing written.")
        return 0

    # Resolve category slugs to ids, and fail loudly on an unknown one.
    cats = request(f"{base}/rest/v1/categories?select=id,slug,name", key)
    by_slug = {c["slug"]: c["id"] for c in cats}
    by_name = {c["name"].lower(): c["id"] for c in cats}
    unknown = sorted({q["category"] for q in good if q["category"] not in by_slug
                      and q["category"] not in by_name})
    if unknown:
        print(f"\nUnknown categories: {', '.join(unknown)}", file=sys.stderr)
        print("Run seed.sql first, or fix the category column.", file=sys.stderr)
        return 1

    # Skip anything already in the table, so a second run is harmless.
    existing: set[str] = set()
    offset, page = 0, 1000
    while True:
        batch = request(
            f"{base}/rest/v1/questions?select=prompt&offset={offset}&limit={page}", key
        ) or []
        existing.update(r["prompt"] for r in batch)
        if len(batch) < page:
            break
        offset += page
    if existing:
        before = len(good)
        good = [q for q in good if q["prompt"] not in existing]
        if before != len(good):
            print(f"\n{before - len(good)} already in the database, skipping those.")

    if not good:
        print("Nothing left to import.")
        return 0

    payload_rows = []
    for q in good:
        row = dict(q)
        row["category_id"] = by_slug.get(q["category"]) or by_name[q["category"]]
        row.pop("category")
        row.pop("_line", None)
        payload_rows.append(row)

    print(f"\nImporting {len(payload_rows)} questions in batches of {args.batch}…")
    saved = 0
    for i in range(0, len(payload_rows), args.batch):
        chunk = payload_rows[i:i + args.batch]
        request(f"{base}/rest/v1/questions", key, method="POST", payload=chunk,
                extra_headers={"Prefer": "return=minimal"})
        saved += len(chunk)
        print(f"   {saved}/{len(payload_rows)}", end="\r", flush=True)

    print(f"\nDone. {saved} questions imported"
          + (f", {skipped_dupes} near-duplicates skipped" if skipped_dupes else "")
          + (f", {len(rejected)} rows rejected" if rejected else "")
          + ".")
    print("\nCheck it in the SQL editor:")
    print("   select status, count(*) from public.questions group by status;")
    return 0


if __name__ == "__main__":
    sys.exit(main())
