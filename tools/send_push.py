#!/usr/bin/env python3
"""Send the daily-round reminder to every subscribed phone that needs it.

Run once a day by .github/workflows/daily-reminder.yml. "Needs it" is decided
in the database by push_targets(): subscribed, not reminded yet today, and
has not started today's daily round (Manila's today).

Environment — never written to disk:

    SUPABASE_URL           https://<ref>.supabase.co
    SUPABASE_SERVICE_KEY   the service_role key (push_targets is closed to anyone else)
    VAPID_PRIVATE_KEY      private_key from tools/vapid_keys.py
    VAPID_SUBJECT          optional; defaults to the site URL. Push services
                           use it to contact whoever runs the sender.

    pip install pywebpush
    python tools/send_push.py --dry-run
    python tools/send_push.py
    python tools/send_push.py --title "Test" --body "Hello" --everyone

--everyone ignores the "already played" and "already reminded" rules and is
for testing. It still only reaches people who turned notifications on.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request

# Scheme and host only: py_vapid rejects an https subject with a path in it.
SITE = "https://jrobles-27.github.io"


def rpc(base: str, key: str, name: str, args: dict):
    req = urllib.request.Request(
        f"{base.rstrip('/')}/rest/v1/rpc/{name}",
        data=json.dumps(args).encode("utf-8"),
        headers={
            "apikey": key,
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            text = resp.read().decode("utf-8")
            return json.loads(text) if text.strip() else None
    except urllib.error.HTTPError as err:
        raise SystemExit(f"{name} failed: HTTP {err.code} {err.read().decode('utf-8', 'replace')[:500]}")


def everyone(base: str, key: str):
    """All subscriptions, for --everyone. Read straight from the table."""
    req = urllib.request.Request(
        f"{base.rstrip('/')}/rest/v1/push_subscriptions?select=endpoint,p256dh,auth",
        headers={"apikey": key, "Authorization": f"Bearer {key}", "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read().decode("utf-8"))


def main() -> int:
    ap = argparse.ArgumentParser(description="Send the daily reminder push notification.")
    ap.add_argument("--title", default="Today's round is ready")
    ap.add_argument("--body", default="Ten new questions are waiting. Keep your streak going.")
    ap.add_argument("--url", default="./play.html?mode=daily", help="Opened when the notification is tapped")
    ap.add_argument("--everyone", action="store_true", help="Testing: ignore the played/reminded rules")
    ap.add_argument("--dry-run", action="store_true", help="List who would get it, send nothing")
    args = ap.parse_args()

    base = (os.environ.get("SUPABASE_URL") or "").strip()
    key = (os.environ.get("SUPABASE_SERVICE_KEY") or "").strip()
    vapid = (os.environ.get("VAPID_PRIVATE_KEY") or "").strip()
    subject = (os.environ.get("VAPID_SUBJECT") or SITE).strip()
    if not base or not key or (not vapid and not args.dry_run):
        print("Set SUPABASE_URL, SUPABASE_SERVICE_KEY and VAPID_PRIVATE_KEY. See the docstring.",
              file=sys.stderr)
        return 2

    targets = everyone(base, key) if args.everyone else (rpc(base, key, "push_targets", {}) or [])
    print(f"{len(targets)} subscription(s) to notify")
    if args.dry_run or not targets:
        return 0

    from pywebpush import WebPushException, webpush

    payload = json.dumps({
        "title": args.title,
        "body": args.body,
        "url": args.url,
        # One reminder per day replaces, rather than stacks on, an unread one.
        "tag": "daily-reminder",
    })

    sent, gone, failed = [], [], 0
    for t in targets:
        try:
            webpush(
                subscription_info={"endpoint": t["endpoint"], "keys": {"p256dh": t["p256dh"], "auth": t["auth"]}},
                data=payload,
                vapid_private_key=vapid,
                vapid_claims={"sub": subject},
                ttl=6 * 60 * 60,  # a reminder that arrives at night is worse than none
            )
            sent.append(t["endpoint"])
        except WebPushException as err:
            status = getattr(err.response, "status_code", None)
            if status in (404, 410):
                gone.append(t["endpoint"])
            else:
                failed += 1
                print(f"  failed ({status}): {str(err)[:200]}", file=sys.stderr)

    rpc(base, key, "push_forget", {"p_sent": sent, "p_gone": gone})
    print(f"sent {len(sent)}, removed {len(gone)} expired, {failed} failed")
    return 1 if failed and not sent else 0


if __name__ == "__main__":
    sys.exit(main())
