"""Serves the web demo locally (docs/WEB_DEMO.md).
    python tools/web/serve.py [dir] [port]      (default build/web_demo, 8060)
The demo uses the no-threads template, so no COOP/COEP headers are needed. --coi adds them
(Cross-Origin-Opener-Policy / Cross-Origin-Embedder-Policy), for trying a threaded export.
"""
import functools
import http.server
import sys

args = [a for a in sys.argv[1:] if not a.startswith("--")]
COI = "--coi" in sys.argv
root = args[0] if args else "build/web_demo"
port = int(args[1]) if len(args) > 1 else 8060


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map,
                      ".wasm": "application/wasm", ".pck": "application/octet-stream", ".js": "text/javascript"}

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        if COI:
            self.send_header("Cross-Origin-Opener-Policy", "same-origin")
            self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        super().end_headers()


http.server.ThreadingHTTPServer.allow_reuse_address = True
srv = http.server.ThreadingHTTPServer(("127.0.0.1", port), functools.partial(Handler, directory=root))
print(f"Echo Loop web demo: http://127.0.0.1:{port}/  ({root}{', COOP/COEP on' if COI else ''})")
srv.serve_forever()
