"""A stand-in for Ollama on 127.0.0.1:11434 that turns a sentence into actions (tests/shell/search_say.sh).

  ollama.py LOG ANSWERS [lo]

ANSWERS is a JSON file: the answer to each sentence, a string sent as it is or the object of docs/specs/say.md section 1. A sentence that is not
in it never gets one. LOG gets a line for each request to /api/generate, and "closed" when the asker went away before its answer. `lo` brings the
loopback up first (a new network namespace starts without it). Prints "ready" once it listens.
"""
import fcntl
import http.server
import json
import select
import socket
import struct
import sys

log_path, answers = sys.argv[1], json.load(open(sys.argv[2], encoding="utf-8"))
MODELS = [{"name": n, "model": n, "size": 2000000000, "capabilities": ["completion"]} for n in ("other:1b", "qwen3.5:4b")]


def log(line):
    with open(log_path, "a", encoding="utf-8") as f:
        f.write(line + "\n")


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def answer(self, body):
        data = json.dumps(body).encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        self.answer({"version": "0.40.25"} if self.path == "/api/version" else {"models": MODELS})

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
        log(body)
        asked = json.loads(body)
        said = answers.get(asked["prompt"])
        if said is None:
            if select.select([self.connection], [], [], 20)[0] and self.connection.recv(1) == b"":
                log("closed")
            self.close_connection = True
            return
        self.answer({"model": asked["model"], "response": said if isinstance(said, str) else json.dumps(said, ensure_ascii=False), "done": True, "done_reason": "stop", "context": [1, 2]})


if "lo" in sys.argv[3:]:
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        fcntl.ioctl(s, 0x8914, struct.pack("16sh", b"lo", 0x1 | 0x40))  # SIOCSIFFLAGS, IFF_UP | IFF_RUNNING
server = http.server.ThreadingHTTPServer(("127.0.0.1", 11434), Handler)
print("ready", flush=True)
server.serve_forever()
