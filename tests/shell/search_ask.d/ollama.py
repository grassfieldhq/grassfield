"""A stand-in for Ollama on 127.0.0.1:11434, and the two places a question must never reach (tests/shell/search_ask.sh).

  ollama.py LOG PROXY_PORT ELSEWHERE_PORT [lo]

One line of JSON in LOG for each thing seen: {"at": "ollama" | "proxy" | "elsewhere", "path", "body"}, and {"at": "closed"} when the
asker went away before the end of an answer. What the question holds chooses the answer: "slow" says one word then waits, "redirect"
answers 307 to ELSEWHERE_PORT, "memory" answers Ollama's error, "cut" stops in the middle, "cite it" cites a passage that there is and one that there is not. The words of Explain
(tests/shell/search_explain.sh, a request with `think`) always hold "slow": only "Snail" makes those wait. `lo` brings the loopback up first (a new
network namespace starts without it). Prints "ready" once the three listen.
"""
import fcntl
import http.server
import json
import select
import socket
import struct
import sys
import threading

log_path, proxy_port, elsewhere_port = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
lock = threading.Lock()


def log(**entry):
    with lock, open(log_path, "a", encoding="utf-8") as f:
        f.write(json.dumps(entry) + "\n")


def handler(name):
    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *args):
            pass

        def whole(self, status, body, **headers):
            self.send_response(status)
            for key, value in headers.items():
                self.send_header(key, value)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            log(at=name, path=self.path, body="")
            if name == "ollama" and self.path == "/api/version":
                self.whole(200, b'{"version":"0.40.25"}')
            elif name == "ollama" and self.path == "/api/tags":
                models = [{"name": "test:1b", "model": "test:1b", "size": 2000000000, "capabilities": ["completion"]},
                          {"name": "vision:1b", "model": "vision:1b", "size": 2000000000, "capabilities": ["completion", "vision"]},
                          {"name": "away:cloud", "model": "away:cloud", "size": 400, "remote_host": "https://ollama.com:443"}]
                self.whole(200, json.dumps({"models": models}).encode())
            else:
                self.whole(404, b"")

        do_CONNECT = do_GET

        def chunk(self, response, done=False):
            data = (json.dumps({"model": "test:1b", "response": response, "done": done}, ensure_ascii=False) + "\n").encode()
            self.wfile.write(b"%x\r\n%s\r\n" % (len(data), data))
            self.wfile.flush()

        def do_POST(self):
            body = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
            log(at=name, path=self.path, body=body)
            if name != "ollama":
                self.whole(200, b'{"response":"from elsewhere","done":true}\n')
                return
            if "redirect" in body:
                self.whole(307, b"", Location="http://127.0.0.1:%d/api/generate" % elsewhere_port)
                return
            if "memory" in body:
                self.whole(500, b'{"error":"model requires more system memory (9.1 GiB) than is available (3.2 GiB)"}')
                return
            self.send_response(200)
            self.send_header("Content-Type", "application/x-ndjson")
            self.send_header("Transfer-Encoding", "chunked")
            self.end_headers()
            if "cite it" in body:
                self.chunk("1 280 € [1], ")
                self.chunk("as [77] says.")
                self.chunk("", True)
                self.wfile.write(b"0\r\n\r\n")
                return
            self.chunk("Un **lac**")
            if "Snail" in body or "slow" in body and "think" not in json.loads(body):
                # The asker's end of the connection becomes readable, and empty, when it closes.
                if select.select([self.connection], [], [], 20)[0] and self.connection.recv(1) == b"":
                    log(at="closed")
                self.close_connection = True
                return
            if "cut" in body:
                self.connection.shutdown(socket.SHUT_RDWR)
                self.close_connection = True
                return
            for word in (" est", " une étendue", " d’eau."):
                self.chunk(word)
            self.chunk("", True)
            self.wfile.write(b"0\r\n\r\n")

    return Handler


if "lo" in sys.argv[4:]:
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        fcntl.ioctl(s, 0x8914, struct.pack("16sh", b"lo", 0x1 | 0x40))  # SIOCSIFFLAGS, IFF_UP | IFF_RUNNING

servers = [http.server.ThreadingHTTPServer(("127.0.0.1", port), handler(name))
           for name, port in (("ollama", 11434), ("proxy", proxy_port), ("elsewhere", elsewhere_port))]
for server in servers:
    threading.Thread(target=server.serve_forever, daemon=True).start()
print("ready", flush=True)
threading.Event().wait()
