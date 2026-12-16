#!/usr/bin/env python3
"""Loopback fixture for the UI captures. Synthetic content only."""
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PAGE = (b"<html><head><title>Developer guides</title></head><body><h1>Documentation</h1>"
        b"<p>Choose a guide to continue.</p><a href='/api'>API overview</a><a href='/files'>Files</a>"
        b"<img src='/cover.png' alt='Cover'></body></html>")


# Extract › Images (Phase 8): many pictures with long names. Image Previews is
# off in the captures, so none of these is ever requested.
IMAGES = (b"<html><head><title>Gallery</title></head><body><h1>Gallery</h1>"
          + b"".join(b"<img src='/pictures/synthetic-photograph-with-a-long-file-name-%d.png' alt='Picture %d'>" % (i, i)
                     for i in range(1, 13))
          + b"</body></html>")


HITS = []


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/count":
            body = str(sum(1 for path in HITS if path.startswith("/intent"))).encode()
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path == "/hits":
            # Every request so far, for "resizing sends nothing" (Phase 8).
            body = str(len(HITS)).encode()
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        HITS.append(self.path)
        if self.path == "/redirect":
            self.send_response(302)
            self.send_header("Location", "/guides")
            self.end_headers()
            return
        body, kind = (b"[1,2,3]", "application/json") if self.path == "/json" else (
            (IMAGES if self.path == "/images" else PAGE), "text/html")
        self.send_response(200)
        if self.path == "/headers":
            # Response > Headers: repeats, a long value and an empty one (Phase 5).
            self.send_header("Set-Cookie", "session=synthetic-a; Path=/; HttpOnly")
            self.send_header("Content-Security-Policy", "default-src 'self'; " + "img-src 'self' data: https://cdn.example.test; " * 6)
            self.send_header("Set-Cookie", "theme=dark; Path=/")
            self.send_header("X-Empty", "")
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
