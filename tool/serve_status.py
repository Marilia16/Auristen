#!/usr/bin/env python3
"""Serves docs/status.html for the preview (the app itself is a Flutter desktop
/ Android app that cannot run in this environment)."""
import http.server, os, functools

PORT = int(os.environ.get("PORT", "3000"))
ROOT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "docs")
Handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=ROOT)
Handler.extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map}

class AppHandler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path in ("/", "/index.html"):
            self.path = "/status.html"
        return super().do_GET()

http.server.ThreadingHTTPServer(("0.0.0.0", PORT), functools.partial(AppHandler, directory=ROOT)).serve_forever()
