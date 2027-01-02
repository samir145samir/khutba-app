"""Test server for the scroll test: the folder of the site, with probe.js added to each page.
  python3 scripts/scroll/server.py <folder> <output folder> [port]
Writes <output>/<run>.jsonl (the measurements) and <output>/<run>/*.png (the pictures)."""
import json
import pathlib
import sys
import threading
import time
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

site, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
port = int(sys.argv[3]) if len(sys.argv) > 3 else 8080
probe = pathlib.Path(__file__).with_name("probe.js").read_bytes()
TAG = b'<script src="/__probe.js"></script>'
# A page with nothing but text: shows how smooth this machine can be at all.
PLAIN = ('<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">'
         '<title>Plain</title></head><body style="font:20px/1.5 sans-serif;margin:24px">'
         + "".join(f"<section><h2>Part {i}</h2>" + "<p>Only text, no pictures and no scripts of its own.</p>" * 9 + "</section>" for i in range(1, 12))
         + "</body></html>").encode()
run, started, state, goto, lock = None, 0, {}, None, threading.Lock()


def write(entry):
    if not run:
        return
    with lock, open(out / f"{run}.jsonl", "a") as f:
        f.write(json.dumps(entry) + "\n")


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args):
        super().__init__(*args, directory=str(site))

    def log_message(self, *args):
        pass

    def answer(self, data, kind="application/json", code=200):
        data = data if isinstance(data, bytes) else json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def do_GET(self):
        global run, started, state, goto
        url = urlparse(self.path)
        ask = {k: v[0] for k, v in parse_qs(url.query).items()}
        if url.path == "/__probe.js":
            return self.answer(probe, "text/javascript")
        if url.path == "/__plain":
            return self.answer(PLAIN.replace(b"</head>", TAG + b"</head>"), "text/html; charset=utf-8")
        if url.path == "/__run":  # a new run begins
            run, started, state = ask["name"], time.time() * 1000, {}
            return self.answer({})
        if url.path == "/__mark":  # the next swipe has this name
            write({"mark": ask["name"], "t": round(time.time() * 1000)})
            return self.answer({})
        if url.path == "/__goto":
            goto = int(ask["y"])
            return self.answer({})
        if url.path == "/__state":
            return self.answer(state)
        page = site / url.path.lstrip("/")
        page = page / "index.html" if page.is_dir() else page
        if page.suffix == ".html" and page.is_file():
            html = page.read_bytes()
            return self.answer(html.replace(b"<head>", b"<head>" + TAG, 1), "text/html; charset=utf-8")
        super().do_GET()

    def do_POST(self):
        global state, goto
        url = urlparse(self.path)
        data = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if url.path == "/__log":
            entry, reply = json.loads(data), {}
            if entry["page"] > started:  # not an old tab
                state = entry["state"]
                write(entry)
                if goto is not None:
                    reply, goto = {"goto": goto}, None
            return self.answer(reply)
        if url.path == "/__shot":
            (out / run).mkdir(exist_ok=True)
            (out / run / (parse_qs(url.query)["name"][0] + ".png")).write_bytes(data)
            return self.answer({})
        self.answer({}, code=404)


out.mkdir(parents=True, exist_ok=True)
ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
