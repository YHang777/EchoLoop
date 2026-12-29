"""Serves the web demo locally (docs/WEB_DEMO.md).
    python tools/web/serve.py [dir] [port]      (default build/web_demo, 8060)
The demo uses the no-threads template, so no COOP/COEP headers are needed. --coi adds them
(Cross-Origin-Opener-Policy / Cross-Origin-Embedder-Policy), for trying a threaded export.
--gzip sends every file gzip-compressed when the browser asks for it, as GitHub Pages does
(measured 2026-12-29: Pages gzips .html, .js, .wasm, .pck and .txt alike), so a throttled load
test (tools/web/load_check.mjs) moves the same bytes as the real site. Compressed copies are
kept in memory per file and refreshed when the file changes.
"""
import functools
import gzip
import http.server
import os
import sys

args = [a for a in sys.argv[1:] if not a.startswith("--")]
COI = "--coi" in sys.argv
GZIP = "--gzip" in sys.argv
root = args[0] if args else "build/web_demo"
port = int(args[1]) if len(args) > 1 else 8060
_gz = {}     # path -> (mtime, size, bytes)


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map,
                      ".wasm": "application/wasm", ".pck": "application/octet-stream", ".js": "text/javascript"}

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        if COI:
            self.send_header("Cross-Origin-Opener-Policy", "same-origin")
            self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        super().end_headers()

    def send_head(self):
        if not GZIP or "gzip" not in self.headers.get("Accept-Encoding", "") or self.headers.get("Range"):
            return super().send_head()
        path = self.translate_path(self.path)
        if os.path.isdir(path):
            path = os.path.join(path, "index.html")
        if not os.path.isfile(path):
            return super().send_head()
        st = os.stat(path)
        got = _gz.get(path)
        if got is None or got[0] != st.st_mtime or got[1] != st.st_size:
            with open(path, "rb") as f:
                got = (st.st_mtime, st.st_size, gzip.compress(f.read(), 6))
            _gz[path] = got
        self.send_response(200)
        self.send_header("Content-Type", self.guess_type(path))
        self.send_header("Content-Encoding", "gzip")
        self.send_header("Content-Length", str(len(got[2])))
        self.end_headers()
        import io
        return io.BytesIO(got[2])


http.server.ThreadingHTTPServer.allow_reuse_address = True
srv = http.server.ThreadingHTTPServer(("127.0.0.1", port), functools.partial(Handler, directory=root))
print(f"Echo Loop web demo: http://127.0.0.1:{port}/  ({root}{', COOP/COEP on' if COI else ''}{', gzip' if GZIP else ''})")
srv.serve_forever()
