#!/usr/bin/env python3
"""The shell's link with Grassfield Connect (tests/shell/connect_link.sh): this process stands for grassfield-connect.

It serves connect/1 on a socket of its own, with the file beside it that says that it is there, and drives the real shell services
through tests/shell/connect_link.d/link.qml: what they show comes back as "SEEN {json}" lines, what they ask as lines of the socket.
"""
import json
import os
import queue
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
PHONE = "a" * 32
LAPTOP = "b" * 32
KEY = "0123456789abcdef"
failures = []


def device(ident, name, kind="phone", reachable=True, battery=72, charging=False, can=("ring", "clipboard", "files")):
    return {"id": ident, "name": name, "kind": kind, "reachable": reachable, "battery": battery, "charging": charging, "can": list(can)}


class Service:
    """grassfield-connect's end of the socket: one shell at a time."""

    def __init__(self, folder):
        self.path = folder / "connect.sock"
        self.ready = folder / "connect-ready"
        self.lines = queue.Queue()
        self.shell = None

    def start(self):
        self.server = socket.socket(socket.AF_UNIX)
        self.server.bind(str(self.path))
        self.server.listen()
        self.ready.write_text("connect/1\n")
        self.server.settimeout(10)
        self.shell = self.server.accept()[0]
        threading.Thread(target=self.read, args=(self.shell,), daemon=True).start()

    def read(self, shell):
        with shell.makefile() as lines:
            for line in lines:
                self.lines.put(json.loads(line))

    def send(self, **line):
        self.shell.sendall((json.dumps(line) + "\n").encode())

    def state(self, *devices):
        self.send(type="state", v="connect/1", devices=list(devices))

    def stop(self):
        self.ready.unlink()
        self.shell.shutdown(socket.SHUT_RDWR)
        self.shell.close()
        self.server.close()
        self.path.unlink()

    def asked(self, seconds=5):
        try:
            return self.lines.get(timeout=seconds)
        except queue.Empty:
            return None

    def silent(self, seconds=0.5):
        time.sleep(seconds)
        return self.lines.empty()


def check(name, ok, got=""):
    if not ok:
        failures.append(f"{name}{': ' + str(got) if got != '' else ''}")


def main():
    work = ROOT / ".dev"
    work.mkdir(exist_ok=True)
    tmp = Path(tempfile.mkdtemp(prefix="connect-link-", dir=work))
    qs = None
    try:
        for name in ("runtime", "home", "state", "config", "cfg", "fake"):
            (tmp / name).mkdir(mode=0o700)
        for entry in (ROOT / "shell").iterdir():
            if entry.name != "shell.qml":
                (tmp / "cfg" / entry.name).symlink_to(entry)
        shutil.copy(HERE / "link.qml", tmp / "cfg/shell.qml")
        fake = tmp / "fake"
        (fake / "do").touch()
        # The folder of the socket is not there yet: the shell makes it, and waits in it.
        folder = tmp / "runtime/connect"
        env = {"PATH": os.environ["PATH"], "HOME": str(tmp / "home"), "XDG_RUNTIME_DIR": str(tmp / "runtime"), "GRASSFIELD_DEV": "1", "GRASSFIELD_VISUAL_FIXTURES": "1",
               "QS_NO_RELOAD_POPUP": "1", "GRASSFIELD_STATE_HOME": str(tmp / "state"), "GRASSFIELD_CONFIG_HOME": str(tmp / "config"),
               "GRASSFIELD_CONNECT_SOCKET": str(folder / "connect.sock"), "GRASSFIELD_CLIPBOARD_HELPER": str(HERE / "fake-helper"),
               "GRASSFIELD_CLIPBOARD_DISPLAY": str(tmp / "runtime/wayland-fake"), "CONNECT_FAKE": str(fake), "QT_QPA_PLATFORM": "offscreen",
               "QML_IMPORT_PATH": f"{ROOT}/ui:{ROOT}/.dev/build/qml", "GRASSFIELD_LANG": "en"}
        qs = subprocess.Popen(["qs", "-p", str(tmp / "cfg"), "--no-color"], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        log = []
        states = []

        def follow():
            for line in qs.stdout:
                log.append(line)
                if "SEEN " in line:
                    states.append(json.loads(line.split("SEEN ", 1)[1]))

        threading.Thread(target=follow, daemon=True).start()

        def seen(name, wanted, seconds=10):
            """Waits for a state of the shell that `wanted` accepts."""
            end = time.monotonic() + seconds
            while time.monotonic() < end:
                if states and wanted(states[-1]):
                    return states[-1]
                time.sleep(0.02)
            check(name, False, states[-1] if states else "".join(log[-20:]))
            return states[-1] if states else {}

        def do(*what):
            with open(fake / "do", "a") as out:
                out.write(json.dumps(what) + "\n")

        def say(*lines):
            with open(fake / "say", "a") as out:
                out.write("\n".join(lines) + "\n")

        def told():
            return (fake / "told").read_text().splitlines() if (fake / "told").exists() else []

        def waits(name, wanted, seconds=5):
            end = time.monotonic() + seconds
            while time.monotonic() < end:
                if wanted(told()):
                    return
                time.sleep(0.02)
            check(name, False, told())

        # Off: nothing is shown, nothing is tried, no helper runs.
        first = seen("the shell starts", lambda s: True, 30)
        end = time.monotonic() + 10
        while not folder.is_dir() and time.monotonic() < end:
            time.sleep(0.02)
        check("off: no tile, no device", first.get("tile") is None and first.get("devices") == [] and not first.get("connected"), first)
        check("the shell makes the folder it waits in, for itself alone", folder.is_dir() and folder.stat().st_mode & 0o777 == 0o700)
        time.sleep(0.5)  # it watches from now on

        service = Service(folder)
        service.start()
        check("it says hello", service.asked() == {"type": "hello", "v": "connect/1"})
        lock = service.asked()
        check("then whether the session is locked", lock == {"type": "lock", "locked": False}, lock)
        service.state(device(PHONE, "Pixel 9", can=["ring", "files"]), device(LAPTOP, "Old\u202e laptop", "laptop", False, 50), {"id": "../x", "name": "no"})
        got = seen("the paired devices", lambda s: len(s["devices"]) == 2)
        check("the name of a device is one plain line", [d["name"] for d in got["devices"]] == ["Pixel 9", "Old laptop"], got["devices"])
        check("the tile names the connected one", got["tile"] == "Pixel 9", got)
        check("no helper without a device that may have the clipboard", told() == [], told())
        do("open")
        got = seen("the detail opens", lambda s: s["rows"])
        check("what the permissions leave", [r[0] for r in got["rows"]] == ["Ring", "Send Files…", "Connect Settings…"], got["rows"])

        # A phone's messages and files (lot C6) have a row each, which opens the app that shows them.
        service.state(device(PHONE, "Pixel 9", can=["ring", "files", "messages", "browse"]))
        got = seen("their rows", lambda s: len(s["rows"]) == 5)
        check("a phone's messages and its files", [r[0] for r in got["rows"]] == ["Ring", "Send Files…", "Open Its Messages", "Open Its Files", "Connect Settings…"], got["rows"])

        # The clipboard is allowed: the helper runs, and what it says goes on.
        service.state(device(PHONE, "Pixel 9"), device(LAPTOP, "Old laptop", "laptop", False))
        waits("the announcing helper starts", lambda t: t and t[0] == f"start --announce --display {tmp}/runtime/wayland-fake")
        waits("and hears that the session is unlocked", lambda t: "R" in t)
        got = seen("its row", lambda s: len(s["rows"]) == 4)
        check("nothing to send yet", got["rows"][1] == ["Send Clipboard", "Nothing to send", False], got["rows"])
        do("press", "Send Clipboard")
        check("a dim row asks for nothing", service.silent())
        say("C", "O\x1f1\x1ftext")
        check("the clipboard changed", service.asked() == {"type": "changed"})
        waits("a copy is asked about, and may be read", lambda t: "Y\x1f1" in t)
        say("P\x1f4242\x1ftext")
        check("then the copy, with its process", service.asked() == {"type": "copied", "pid": 4242})
        seen("now it can be sent", lambda s: s["ready"] and s["rows"][1] == ["Send Clipboard", "", True])

        # What the rows ask, and what comes of it.
        do("press", "Ring")
        ask = service.asked()
        check("Ring", ask and ask["type"] == "ring" and ask["device"] == PHONE and ask["seq"] > 0, ask)
        service.send(type="answer", seq=ask["seq"], error="unreachable")
        seen("a device that does not answer", lambda s: s["last"] and s["last"]["failed"])
        do("press", "Send Clipboard")
        ask = service.asked()
        check("Send Clipboard", ask and ask["type"] == "send-clipboard" and ask["device"] == PHONE, ask)
        service.send(type="answer", seq=ask["seq"] - 1, error="late")
        service.send(type="answer", seq=ask["seq"], error="")
        got = seen("sent", lambda s: s["last"] and s["last"]["done"])
        check("the row says so", got["rows"][1] == ["Send Clipboard", "Sent", True], got["rows"])
        say("C")
        seen("until the clipboard changes", lambda s: not s["ready"] and s["last"] is None)
        check("and Connect is told", service.asked() == {"type": "changed"})

        # A transfer in In Progress, and its Stop.
        service.send(type="ongoing", id=KEY, app="org.grassfield.Connect", kind="transfer", title="Pixel 9", subtitle="3 files", progress=0.4, started=None, ends=None,
                     actions=[{"id": "stop", "label": "Stop"}], redacted=False)
        seen("a transfer", lambda s: s["ongoing"] == [["Pixel 9", "connect"]])
        do("ongoing", KEY, "stop")
        check("its Stop goes to Connect", service.asked() == {"type": "ongoing-action", "id": KEY, "action": "stop"})
        service.send(type="ongoing-end", id=KEY)
        seen("its end", lambda s: s["ongoing"] == [])

        # The lock.
        do("lock", True)
        check("the lock is told", service.asked() == {"type": "lock", "locked": True})
        waits("to the helper too", lambda t: "P" in t)
        say("O\x1f2\x1ftext")
        waits("a copy while locked is not read", lambda t: "N\x1f2" in t)
        say("L\x1f1")
        seen("the compositor's own lock", lambda s: s["locked"])
        say("L\x1f0")
        do("lock", False)
        check("and the unlock", service.asked() == {"type": "lock", "locked": False})
        do("press", "Send Files…")
        ask = service.asked()
        check("Send Files opens the chooser", ask and ask["type"] == "choose-files" and ask["device"] == PHONE, ask)

        # Lines that are not connect/1 change nothing.
        service.shell.sendall(b"nonsense\n[]\n{\"type\":\"state\",\"v\":\"connect/9\",\"devices\":[]}\n")
        service.send(type="ongoing", id=KEY, app="org.grassfield.Connect", kind="transfer", title="Pixel 9", subtitle="", progress=0.1, started=None, ends=None, actions=[], redacted=False)
        got = seen("lines that are not understood change nothing", lambda s: s["ongoing"])
        check("the devices stay", len(got["devices"]) == 2, got)

        # Turned off, then on again.
        service.stop()
        got = seen("turned off: everything it showed goes", lambda s: not s["connected"] and s["devices"] == [] and s["ongoing"] == [] and s["tile"] is None)
        check("its detail closes", got["expanded"] == "", got["expanded"])
        time.sleep(0.3)
        again = Service(folder)
        again.start()
        check("on again: it comes back by itself", again.asked() == {"type": "hello", "v": "connect/1"})
        again.state(device(PHONE, "Pixel 9"))
        seen("with its devices", lambda s: len(s["devices"]) == 1)
        again.stop()
        do("quit")
        qs.wait(10)
        for line in log:
            if any(word in line for word in ("TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a function")):
                check("no QML error", False, line.strip())
    except (KeyError, IndexError, OSError, TypeError) as e:
        check("the scenario stopped", False, f"{type(e).__name__}: {e}")
    finally:
        if qs and qs.poll() is None:
            qs.kill()
            qs.wait()
        shutil.rmtree(tmp, ignore_errors=True)
    for failure in failures:
        print("FAIL: connect_link " + failure)
    if not failures:
        print("PASS: connect_link the shell's link with Grassfield Connect (devices, clipboard, rows, In Progress, lock, off and on)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
