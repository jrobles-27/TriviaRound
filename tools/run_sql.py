#!/usr/bin/env python3
"""Run this project's SQL files against Supabase.

This machine has no psql, no Supabase CLI and no Postgres driver, so the route
in is the Management API — the same endpoint the dashboard's SQL editor posts
to. Nothing here needs installing.

Credentials come from the environment and are never written to disk:

    SUPABASE_PROJECT_REF   the bit before .supabase.co in your project URL
    SUPABASE_PAT           a personal access token, sbp_...
                           Account settings -> Access Tokens -> Generate

Usage:

    python tools/run_sql.py --list
    python tools/run_sql.py --all --dry-run
    python tools/run_sql.py --all
    python tools/run_sql.py supabase/country.sql
    python tools/run_sql.py --sql "select count(*) from public.questions;"

A personal access token can reach every project on the account, so generate
one for this, use it, and revoke it when the setup is done.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

API = "https://api.supabase.com/v1/projects/{ref}/database/query"
TIMEOUT = 180

# The order matters: each file leans on the ones before it.
ORDER = [
    ("supabase/schema.sql", "tables, row-level security, grading functions"),
    ("supabase/seed.sql", "15 categories, 5 tags, 25 starter questions"),
    ("supabase/match.sql", "match rooms, live scoreboard, server-held clock"),
    ("supabase/content.sql", "archive, category and ranking reads"),
    ("supabase/admin.sql", "admin stats, moderation, question import"),
    ("supabase/country.sql", "the country column and the functions that carry it"),
]


def run_sql(ref: str, token: str, sql: str):
    body = json.dumps({"query": sql}).encode("utf-8")
    req = urllib.request.Request(
        API.format(ref=ref),
        data=body,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            text = resp.read().decode("utf-8")
            return True, (json.loads(text) if text.strip() else [])
    except urllib.error.HTTPError as err:
        raw = err.read().decode("utf-8", "replace")
        try:
            detail = json.loads(raw).get("message", raw)
        except json.JSONDecodeError:
            detail = raw
        return False, f"HTTP {err.code}: {detail[:1500]}"
    except urllib.error.URLError as err:
        return False, f"could not reach the Management API: {err.reason}"


def main() -> int:
    ap = argparse.ArgumentParser(description="Run SQL against the Supabase project.")
    ap.add_argument("files", nargs="*", type=Path)
    ap.add_argument("--all", action="store_true", help="Run the six project files in order")
    ap.add_argument("--sql", help="Run one statement given on the command line")
    ap.add_argument("--list", action="store_true", help="Show the file order and stop")
    ap.add_argument("--dry-run", action="store_true", help="Say what would run, send nothing")
    args = ap.parse_args()

    if args.list:
        for i, (path, what) in enumerate(ORDER, 1):
            mark = "ok " if Path(path).exists() else "?? "
            print(f" {mark}{i}. {path:<24} {what}")
        return 0

    jobs: list[tuple[str, str]] = []
    if args.all:
        for path, _ in ORDER:
            p = Path(path)
            if not p.exists():
                print(f"Missing: {path}", file=sys.stderr)
                return 2
            jobs.append((path, p.read_text(encoding="utf-8")))
    for f in args.files:
        if not f.exists():
            print(f"Missing: {f}", file=sys.stderr)
            return 2
        jobs.append((str(f), f.read_text(encoding="utf-8")))
    if args.sql:
        jobs.append(("--sql", args.sql))

    if not jobs:
        ap.print_help()
        return 2

    if args.dry_run:
        print("Would run, in order:")
        for name, sql in jobs:
            lines = len(sql.splitlines())
            print(f"   {name}  ({lines} lines, {len(sql):,} characters)")
        print("\nDry run, nothing sent.")
        return 0

    ref = (os.environ.get("SUPABASE_PROJECT_REF") or "").strip()
    token = (os.environ.get("SUPABASE_PAT") or "").strip()
    if not ref or not token:
        print("Set SUPABASE_PROJECT_REF and SUPABASE_PAT first. See the docstring.",
              file=sys.stderr)
        return 2

    for name, sql in jobs:
        # ASCII only: the Windows console codepage mangles anything else.
        print(f"-> {name} ... ", end="", flush=True)
        ok, result = run_sql(ref, token, sql)
        if not ok:
            print("FAILED")
            print(f"\n{result}\n", file=sys.stderr)
            print("Stopped. Nothing after this file was run.", file=sys.stderr)
            return 1
        if isinstance(result, list) and result:
            print(f"ok ({len(result)} row{'s' if len(result) != 1 else ''})")
            for row in result[:20]:
                print(f"     {row}")
            if len(result) > 20:
                print(f"     …and {len(result) - 20} more")
        else:
            print("ok")

    print("\nAll done.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
