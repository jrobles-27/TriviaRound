#!/usr/bin/env python3
"""The local dev server, with caching turned off.

`python -m http.server` sends no Cache-Control at all, so a browser is free to
cache heuristically — roughly a tenth of the file's age — and an old file can
sit in the cache for hours. Editing a JS module and seeing no change, with no
request reaching the server, is that and not your code.

Production is unaffected: GitHub Pages sends its own ten-minute Cache-Control,
which replaces the guess.

    python tools/serve.py          # port 8000
    python tools/serve.py 8080
"""

from __future__ import annotations

import sys
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class NoCacheHandler(SimpleHTTPRequestHandler):
    def send_head(self):
        # A browser holding an old copy asks "changed since?", and the base
        # handler answers 304 from the file's mtime before any of our headers
        # are sent. Forget the question and the answer is always the file.
        del self.headers["If-Modified-Since"]
        del self.headers["If-None-Match"]
        return super().send_head()

    def end_headers(self):
        self.send_header("Cache-Control", "no-store, must-revalidate")
        self.send_header("Pragma", "no-cache")
        self.send_header("Expires", "0")
        super().end_headers()

    def send_header(self, keyword, value):
        # Without Last-Modified there is nothing for the browser to cache
        # heuristically, which is what made a stale module stick for hours.
        if keyword.lower() == "last-modified":
            return
        super().send_header(keyword, value)


def main() -> int:
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8000
    handler = partial(NoCacheHandler, directory=str(ROOT))
    with ThreadingHTTPServer(("", port), handler) as httpd:
        print(f"Trivia Round on http://localhost:{port}  (caching off)")
        print(f"Serving {ROOT}")
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\nStopped.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
