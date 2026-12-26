#!/usr/bin/env python3
"""The channel of Act, from the program's side (tests/shell/agent_link.sh): grassfield-mcp itself, then peers that do not behave.

drive.py PROGRAM CONFIG_FILE SHELL_DIR: prints PASS or FAIL lines, exits 1 on any failure.
"""
import importlib.machinery
import importlib.util
import json
import os
import socket
import stat
import subprocess
import sys
import time

program, config, shell = sys.argv[1:4]
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("grassfield_mcp", program)
mcp = importlib.util.module_from_spec(importlib.util.spec_from_loader("grassfield_mcp", loader))
loader.exec_module(mcp)
folder = os.path.join(os.environ["XDG_RUNTIME_DIR"], "grassfield", "agent")
failed = False


def check(name, ok, seen=""):
    global failed
    failed = failed or not ok
    print(("PASS" if ok else "FAIL") + ": agent_link: " + name + ("" if ok else " [%r]" % (seen,)), flush=True)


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
    text = json.dumps({"version": 1, "agents": {"enabled": on}})
    with open(config + ".new", "w") as f:
        f.write(text)
    os.rename(config + ".new", config)
    return until(lambda: status()["enabled"] is on)


def says():
    done = subprocess.run([program, "--check"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=20)
    return done.returncode, done.stdout.decode().strip()


def why(name=""):
    try:
        mcp.Channel(name).close()
        return "accepted"
    except mcp.Refused as e:
        return e.why


def raw(send=b""):
    """A program that asks as grassfield-mcp does, then writes `send`: (its connection, the id it asked with)."""
    os.makedirs(folder, 0o700, exist_ok=True)
    path = os.path.join(folder, os.urandom(16).hex() + ".sock")
    server = socket.socket(socket.AF_UNIX)
    server.bind(path)
    server.listen(1)
    server.settimeout(4)
    rid = os.urandom(16).hex()
    answer = ipc("agent", "open", rid, path)
    if answer != "accepted":
        raise SystemExit("raw: " + answer)
    conn, _ = server.accept()
    server.close()
    os.unlink(path)
    conn.sendall(send.replace(b"ID", rid.encode()))
    conn.settimeout(4)
    return conn


def ended(conn):
    """Whether the shell closes, and what it said before."""
    said = b""
    try:
        while True:
            got = conn.recv(4096)
            if not got:
                return True, said
            said += got
    except OSError:
        return False, said


kept = os.environ.pop("XDG_RUNTIME_DIR")
check("without its variable, the runtime folder is this user's own", mcp.runtime_dir() == "/run/user/%d" % os.getuid(), mcp.runtime_dir())
os.environ["XDG_RUNTIME_DIR"] = kept
check("off by default, and that is all it says", says() == (1, "Agents are off: turn them on in Settings."), says())
check("the switch is followed", switch(True))
check("on: the session answers", says() == (0, "This session answers agents."), says())
check("the program's end ends the channel", until(lambda: status()["channels"] == []), status())
st = os.stat(folder)
check("a private folder, and no socket left in it", stat.S_IMODE(st.st_mode) == 0o700 and os.listdir(folder) == [], (oct(st.st_mode), os.listdir(folder)))

one = mcp.Channel("zqx \u202eAgent\n")
check("who asks, by its own word, cleaned", status()["channels"] == [{"name": "zqx Agent", "greeted": True}], status())
words = []
for tool in ("run", "open"):
    try:
        words.append(one.request(tool, {}))
    except mcp.Refused as e:
        words.append(e.why)
check("a tool that is not in the list is refused, and the channel stays", words == ["unknown", "unknown"], words)

more = [mcp.Channel(str(i)) for i in range(7)]
check("eight at once, a ninth is told so", why() == "busy" and len(status()["channels"]) == 8, status())
more.pop().close()
check("its place is free once one ends", until(lambda: len(status()["channels"]) == 7) and why() == "accepted")
for c in more:
    c.close()
until(lambda: len(status()["channels"]) == 1)

hello = b'{"hello": "ID", "name": "x"}\n'
ready = b'{"ready":1}\n'
for name, send, before in (("a wrong first line", b'{"hello": "0", "name": "x"}\n', b""), ("no JSON", hello + b"open the door\n", ready), ("a request of another form", hello + b'{"n": 1, "tool": "x", "sudo": true}\n', ready), ("a line without an end", b"a" * 9000, b"")):
    got = ended(raw(send))
    check(name + " closes the channel", got == (True, before), got)
start = time.monotonic()
silent = ended(raw())
check("no first line within 2 s closes it", silent == (True, b"") and 1.5 < time.monotonic() - start < 3.9, (silent, time.monotonic() - start))

rid, name = "0" * 32, "0" * 32 + ".sock"
check("only the program's form", [ipc("agent", "open", *a) for a in (("x", folder + "/" + name), (rid, "/tmp/" + name), (rid, folder + "/../agent/" + name), (rid, folder + "/a.sock"))] == ["refused"] * 4)
check("a socket that is not there leaves nothing behind", ipc("agent", "open", rid, folder + "/" + name) == "accepted" and until(lambda: len(status()["channels"]) == 1), status())
check("and the next one works", why() == "accepted")

ipc("probe", "lock", "on")
check("the lock ends every channel", ended(one.conn)[0] and status()["channels"] == [], status())
check("locked: said, nothing opens", says() == (1, "The session is locked."), says())
ipc("probe", "lock", "off")
two = mcp.Channel("again")
check("unlocked: it opens again", len(status()["channels"]) == 1)
check("the switch turned off ends every channel", switch(False) and ended(two.conn)[0] and why() == "off", status())
sys.exit(1 if failed else 0)
