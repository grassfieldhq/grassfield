"""What the drivers of tests/shell/agent_link.sh share: the test shell through `qs ipc`, its settings file, and an agent that starts
grassfield-mcp. Every driver is run as DRIVER PROGRAM CONFIG_FILE SHELL_DIR, prints PASS or FAIL lines and exits 1 on any failure."""
import json
import os
import subprocess
import sys
import time

program, config, shell = sys.argv[1:4]
failed = False


def check(name, ok, seen=""):
    global failed
    failed = failed or not ok
    print(("PASS" if ok else "FAIL") + ": agent_link: " + name + ("" if ok else " [%r]" % (seen,)), flush=True)


def leave():
    sys.exit(1 if failed else 0)


def ipc(*args):
    done = subprocess.run(["qs", "ipc", "-p", shell, "call", *args], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=8)
    return done.stdout.decode().strip()


def status():
    return json.loads(ipc("agent", "status"))


def until(cond, seconds=4):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if cond():
            return True
        time.sleep(0.05)
    return False


def switch(on):
    with open(config + ".new", "w") as f:
        json.dump({"version": 1, "agents": {"enabled": on}}, f)
    os.rename(config + ".new", config)
    return until(lambda: status()["enabled"] is on)


NOW = "2026-07-28"
META = {"io.modelcontextprotocol/protocolVersion": NOW, "io.modelcontextprotocol/clientCapabilities": {}, "io.modelcontextprotocol/clientInfo": {"name": "zqx-agent", "version": "1"}}


class Agent:
    def __init__(self, env=None):
        self.p = subprocess.Popen([program], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)
        self.n = 0

    def line(self, raw):
        self.p.stdin.write(raw + b"\n")
        self.p.stdin.flush()

    def read(self):
        return json.loads(self.p.stdout.readline())

    def send(self, method, params=None, now=False):
        self.n += 1
        params = dict(params or {}, **({"_meta": META} if now else {}))
        self.line(json.dumps({"jsonrpc": "2.0", "id": self.n, "method": method, "params": params}).encode())

    def answer(self):
        answer = self.read()
        assert answer["jsonrpc"] == "2.0" and answer["id"] == self.n, answer
        return answer.get("result", answer.get("error"))

    def ask(self, method, params=None, now=False):
        self.send(method, params, now)
        return self.answer()

    def end(self):
        self.p.stdin.close()
        code = self.p.wait(4)
        return code, self.p.stdout.read(), self.p.stderr.read()
