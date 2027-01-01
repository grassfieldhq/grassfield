"""A stand-in for Ollama on 127.0.0.1:11434, and the two places a question must never reach (tests/shell/search_ask.sh).

  ollama.py LOG PROXY_PORT ELSEWHERE_PORT [lo]

One line of JSON in LOG for each thing seen: {"at": "ollama" | "proxy" | "elsewhere", "path", "body"}, and {"at": "closed"} when the
asker went away before the end of an answer. What the question holds chooses the answer: "turn into NAME" gives this program that name, "slow" says one word then waits, "redirect"
answers 307 to ELSEWHERE_PORT, "memory" answers Ollama's error, "cut" stops in the middle, "cite it" cites a passage that there is and one that there is not, "port 8080" says a command and what it does. A question that
starts with "reason" is put to a model that reasons first, unless it is told not to, and has no room left for its answer; one that starts with "never stops" to a model that
reasons whatever it is told; one that starts with "a tale" fills the room with its answer; one that starts with "aloud" gets three sentences and a block of code. The words of Explain (tests/shell/search_explain.sh) hold "slow" without starting with
it: only "Snail" makes those wait, and "Sphinx" gives them no answer. `lo` brings the loopback up first (a new network namespace starts without it). Prints "ready" once the three listen.
OLLAMA_STAND_IN_ALSO: more models that it has, their names with a comma between them.
"""
import ctypes
import fcntl
import http.server
import json
import os
import re
import select
import socket
import struct
import sys
import threading

# As Ollama's own program: Search says so when another one holds the port (passedBy, shell/search/LocalModel.js). OLLAMA_STAND_IN gives another name.
ctypes.CDLL(None).prctl(15, os.environ.get("OLLAMA_STAND_IN", "ollama").encode(), 0, 0, 0)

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
                also = [{"name": n, "model": n, "size": 2000000000, "capabilities": ["completion"]} for n in os.environ.get("OLLAMA_STAND_IN_ALSO", "").split(",") if n]
                models = also + [{"name": "test:1b", "model": "test:1b", "size": 2000000000, "capabilities": ["completion"]},
                          {"name": "vision:1b", "model": "vision:1b", "size": 2000000000, "capabilities": ["completion", "vision"]},
                          {"name": "away:cloud", "model": "away:cloud", "size": 400, "remote_host": "https://ollama.com:443"}]
                self.whole(200, json.dumps({"models": models}).encode())
            else:
                self.whole(404, b"")

        do_CONNECT = do_GET

        def chunk(self, response, done=False, **more):
            said = {"message": {"role": "assistant", "content": response}} if self.path == "/api/chat" else {"response": response}
            data = (json.dumps({"model": "test:1b", **said, "done": done, **more}, ensure_ascii=False) + "\n").encode()
            self.wfile.write(b"%x\r\n%s\r\n" % (len(data), data))
            self.wfile.flush()

        def do_POST(self):
            body = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
            log(at=name, path=self.path, body=body)
            if name != "ollama":
                self.whole(200, b'{"response":"from elsewhere","done":true}\n')
                return
            # Another program holds the port from now on, as far as Search can see.
            turned = re.search(r"turn into ([a-z]+)", body)
            if turned:
                with open("/proc/self/task/%d/comm" % os.getpid(), "w", encoding="ascii") as f:
                    f.write(turned[1])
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
            if "port 8080" in body:
                for piece in ("```bash\n$ lsof", " -i :8080\n```\n", "It says which\u202e program", " has that port."):
                    self.chunk(piece)
                self.chunk("", True)
                self.wfile.write(b"0\r\n\r\n")
                return
            asked = json.loads(body)
            # A question that follows others is in the last of them (/api/chat).
            prompt = asked["messages"][-1]["content"] if "messages" in asked else asked.get("prompt", "")
            if prompt.startswith("never stops") or "Sphinx" in body or prompt.startswith("reason") and asked.get("think") is not False:
                for word in ("The person", " wants", " a lake."):
                    self.chunk("", thinking=word)
                self.chunk("", True, done_reason="length")
                self.wfile.write(b"0\r\n\r\n")
                return
            # A text to correct (tests/shell/jose_beside.sh): the one that has mistakes, or the text itself.
            if prompt.startswith("Correct the mistakes"):
                text = prompt.split("<text>\n")[1].split("\n</text>")[0]
                self.chunk("Salut, j’arrive en retard" if "jarive" in text else text)
                self.chunk("", True)
                self.wfile.write(b"0\r\n\r\n")
                return
            if prompt.startswith("aloud"):
                for piece in ("Lakes are ", "**still**. The water", " is deep.\n\n```\nls\n```\nIt is cold in the winter."):
                    self.chunk(piece)
                self.chunk("", True)
                self.wfile.write(b"0\r\n\r\n")
                return
            self.chunk("Un **lac**")
            if prompt.startswith("a tale"):
                self.chunk(" sans", True, done_reason="length")
                self.wfile.write(b"0\r\n\r\n")
                return
            if "Snail" in body or prompt.startswith("slow"):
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
