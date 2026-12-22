"""`aceprep serve`: run the ACE web app locally ("Pro mode").

Serves the web/ folder, plus each --source folder at /sources/<i>/, and
answers /config.json with the published sources followed by the local ones.
Binds to 127.0.0.1 only: it is a personal tool, not a public server.
"""
from __future__ import annotations

import json
import os
import posixpath
import urllib.parse
import webbrowser
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer


def find_web_dir() -> str:
    here = os.path.dirname(os.path.abspath(__file__))
    cand = os.path.normpath(os.path.join(here, "..", "..", "..", "web"))
    if not os.path.isdir(cand):
        raise SystemExit(f"cannot find the web/ folder (looked in {cand})")
    return cand


def build_config(web_dir: str, sources: list[tuple[str, str]]) -> bytes:
    with open(os.path.join(web_dir, "config.json")) as f:
        cfg = json.load(f)
    # relative URLs pointing outside web/ cannot be served; local sources replace them
    published = [s for s in cfg.get("sources", []) if not s["url"].startswith("../")]
    local = [{"name": name, "url": f"sources/{i}", "local": True} for i, (name, _) in enumerate(sources)]
    cfg["sources"] = published + local
    cfg["mode"] = "pro"
    return json.dumps(cfg, indent=1).encode()


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *a, web_dir: str, sources: list[tuple[str, str]], **kw):
        self.web_dir, self.sources = web_dir, sources
        super().__init__(*a, directory=web_dir, **kw)

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def do_GET(self):
        path = urllib.parse.urlparse(self.path).path
        if path == "/config.json":
            body = build_config(self.web_dir, self.sources)
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        super().do_GET()

    def translate_path(self, path):
        p = posixpath.normpath(urllib.parse.unquote(urllib.parse.urlparse(path).path))
        parts = [x for x in p.split("/") if x]
        if len(parts) >= 2 and parts[0] == "sources" and parts[1].isdigit():
            i = int(parts[1])
            if i < len(self.sources):
                root = self.sources[i][1]
                rest = [x for x in parts[2:] if x not in ("..", ".")]
                return os.path.join(root, *rest)
        return super().translate_path(path)

    def log_message(self, fmt, *args):  # quieter: only errors
        if args and str(args[1])[:1] in "45":
            super().log_message(fmt, *args)


def serve(source_dirs: list[str], port: int = 8765, open_browser: bool = True) -> None:
    web_dir = find_web_dir()
    sources = []
    repo_store = os.path.normpath(os.path.join(web_dir, "..", "ace_store"))
    for d in source_dirs or ([repo_store] if os.path.isdir(repo_store) else []):
        d = os.path.abspath(os.path.expanduser(d))
        if not os.path.isfile(os.path.join(d, "catalog.json")):
            print(f"warning: {d} has no catalog.json; skipped")
            continue
        sources.append((f"Local: {os.path.basename(d.rstrip(os.sep))}", d))
    httpd = ThreadingHTTPServer(("127.0.0.1", port), partial(Handler, web_dir=web_dir, sources=sources))
    url = f"http://127.0.0.1:{port}/"
    print(f"ACE (Pro mode) at {url}")
    for name, d in sources:
        print(f"  source {name}: {d}")
    print("Ctrl-C to stop.")
    if open_browser:
        webbrowser.open(url)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
