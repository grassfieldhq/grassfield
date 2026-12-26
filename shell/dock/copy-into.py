#!/usr/bin/python3 -I
"""Copies files and folders into a folder of the Dock (Dock.qml, FolderCopies.qml; docs/specs/dock.md requirement 27).

    copy-into.py TARGET PATH...

Each item is copied whole beside its place, in a hidden folder of TARGET, then given its name there: a copy that fails (no room, a
folder one cannot write) leaves nothing behind, and an item never takes the place of another one. When its name is in use it takes
the next free one, numbered as the desktop's Keep Both does ("a.txt", "a 2.txt").
Prints one JSON object a line: {"progress": 0..1} while it copies, then {"done": [names], "failed": [names], "why": "..."} (why:
cp's own last words, for the journal). Exit 0 when every item arrived, 1 otherwise, 2 for wrong arguments. A reader that goes away
(the shell restarts) does not stop it.
"""
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time

EVERY = 0.5  # seconds between two looks at how far the copy is


def say(**line):
    try:
        print(json.dumps(line), flush=True)
    except OSError:
        # Nobody reads any more: the copy goes on.
        os.dup2(os.open(os.devnull, os.O_WRONLY), 1)


def size_of(path):
    """The bytes under `path`, links not followed; what goes away meanwhile counts for nothing."""
    try:
        if os.path.islink(path) or not os.path.isdir(path):
            return os.lstat(path).st_size
        with os.scandir(path) as found:
            return sum(size_of(e.path) for e in found)
    except OSError:
        return 0


def split(name):
    """As the desktop numbers a name (IconsLogic.splitExt): before its extension, a leading dot being part of the name."""
    at = name.rfind(".")
    return (name[:at], name[at:]) if at > 0 else (name, "")


def settle(whole, folder, name):
    """Gives `whole` the name `name` in `folder`, or the next free one; "" when it could not."""
    base, ext = split(name)
    for i in range(1, 10000):
        candidate = name if i == 1 else "%s %d%s" % (base, i, ext)
        to = os.path.join(folder, candidate)
        if os.path.lexists(to):
            continue
        # Never over an item that came meanwhile: mv then fails and the next name is tried.
        r = subprocess.run(["mv", "--update=none-fail", "--no-target-directory", "--", whole, to], stderr=subprocess.DEVNULL, check=False)
        if r.returncode == 0:
            return candidate
        if not os.path.lexists(to):
            return ""
    return ""


def main(argv):
    if len(argv) < 3 or not all(p.startswith("/") and ".." not in p.split("/") for p in argv[1:]):
        print("usage: copy-into.py TARGET PATH...   (absolute paths)", file=sys.stderr)
        return 2
    folder, sources = argv[1], [p.rstrip("/") for p in argv[2:]]
    done, failed, why = [], [], ""
    try:
        work = tempfile.mkdtemp(prefix=".grassfield-copy-", dir=folder)
    except OSError as e:
        say(done=[], failed=[os.path.basename(p) for p in sources], why=str(e))
        return 1
    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sig, lambda *_: sys.exit(1))
    try:
        total = max(1, sum(size_of(p) for p in sources))
        behind = 0
        for n, source in enumerate(sources):
            name = os.path.basename(source)
            part = os.path.join(work, str(n))
            with tempfile.TemporaryFile() as words:
                cp = subprocess.Popen(["cp", "-a", "--reflink=auto", "--no-target-directory", "--", source, part], stdin=subprocess.DEVNULL,
                                      stdout=subprocess.DEVNULL, stderr=words)
                try:
                    while True:
                        try:
                            code = cp.wait(timeout=EVERY)
                            break
                        except subprocess.TimeoutExpired:
                            began = time.monotonic()
                            say(progress=round(min(0.99, (behind + size_of(part)) / total), 3))
                            # A folder of a hundred thousand files is not measured twice a second.
                            time.sleep(min(5.0, 4 * (time.monotonic() - began)))
                finally:
                    if cp.poll() is None:
                        cp.terminate()
                        cp.wait()
                words.seek(0)
                said = words.read(4096).decode("utf-8", "replace").strip().splitlines()
            settled = settle(part, folder, name) if code == 0 else ""
            if settled:
                done.append(settled)
                behind += size_of(os.path.join(folder, settled))
            else:
                failed.append(name)
                why = said[-1] if said else why or "cp exit %d" % code
                shutil.rmtree(part, ignore_errors=True)
                if os.path.lexists(part):
                    os.unlink(part)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    say(done=done, failed=failed, why=why)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
