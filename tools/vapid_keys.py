#!/usr/bin/env python3
"""Make the key pair that lets this site send push notifications.

Web push signs every notification with a VAPID key, so the phone's push
service (Apple's, Google's, Mozilla's) can tell the message came from the
same server the phone subscribed to. There are two halves:

  public key   goes in assets/js/config.js as VAPID_PUBLIC_KEY. Public by
               design: the browser hands it to the push service when
               somebody turns notifications on.
  private key  goes in the GitHub repository secret VAPID_PRIVATE_KEY, where
               the daily-reminder workflow reads it. Never commit it.

    python tools/vapid_keys.py                       # writes ~/.triviaround/vapid.json
    python tools/vapid_keys.py --out D:/keys/vapid.json

The file is written outside the repository on purpose. Only the public key is
printed.

Make keys once. New keys orphan every existing subscription: phones that
subscribed with the old public key will reject anything signed with the new
private key, and everybody would have to turn notifications off and on again.
"""

from __future__ import annotations

import argparse
import base64
import json
import sys
from pathlib import Path

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec


def b64url(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def main() -> int:
    ap = argparse.ArgumentParser(description="Generate a VAPID key pair for web push.")
    ap.add_argument("--out", type=Path, default=Path.home() / ".triviaround" / "vapid.json")
    ap.add_argument("--force", action="store_true", help="Overwrite an existing key file")
    args = ap.parse_args()

    if args.out.exists() and not args.force:
        keys = json.loads(args.out.read_text(encoding="utf-8"))
        print(f"Keys already exist at {args.out} (pass --force to replace them).")
        print(f"VAPID_PUBLIC_KEY = '{keys['public_key']}'")
        return 0

    key = ec.generate_private_key(ec.SECP256R1())
    private_raw = key.private_numbers().private_value.to_bytes(32, "big")
    public_raw = key.public_key().public_bytes(
        serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint
    )

    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(
        json.dumps({"public_key": b64url(public_raw), "private_key": b64url(private_raw)}, indent=2),
        encoding="utf-8",
    )
    print(f"Wrote {args.out}")
    print(f"VAPID_PUBLIC_KEY = '{b64url(public_raw)}'")
    print("Put private_key from that file in the GitHub secret VAPID_PRIVATE_KEY.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
