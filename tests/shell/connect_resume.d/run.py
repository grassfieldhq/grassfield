#!/usr/bin/env python3
"""Continue and resume in the shell (tests/shell/connect_resume.sh): this process stands for grassfield-connect.

The shell is staged: SessionResume.qml reads its windows and desktops from ResumeStage.qml, and starts programs through it. The
rest is the shell's own code. What it shows comes back as "SEEN {json}" lines, what it asks as lines of the socket (the same
service as tests/shell/connect_link.d/run.py).
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "connect_link.d"))
from run import LAPTOP, Service, check, device, failures  # noqa: E402

OTHER = "c" * 32
KEY = "0123456789abcdef"
ITEMS = [
    {"name": "Work", "items": [
        {"app": "org.grassfield.Preview", "name": "Preview", "title": "report.pdf", "kind": "file", "size": 2_400_000, "standing": "copy"},
        {"app": "org.example.Web", "name": "Web", "title": "Grassfield", "kind": "url", "size": 0, "standing": "here"},
        {"app": "com.nowhere.Paint", "name": "Paint", "title": "", "kind": "app", "size": 0, "standing": "here"}]},
    {"name": "", "items": [
        {"app": "org.grassfield.Files", "name": "Files", "title": "Budget", "kind": "folder", "size": 0, "standing": "absent"},
        {"app": "org.example.Web", "name": "Web", "title": "", "kind": "app", "size": 0, "standing": "here"}]},
]


def stage(tmp):
    """The shell, with the compositor and the launches of SessionResume.qml replaced by ResumeStage.qml."""
    cfg = tmp / "cfg"
    for entry in (ROOT / "shell").iterdir():
        if entry.name not in ("shell.qml", "services"):
            (cfg / entry.name).symlink_to(entry)
    (cfg / "services").mkdir()
    for entry in (ROOT / "shell/services").iterdir():
        if entry.name not in ("SessionResume.qml", "qmldir"):
            (cfg / "services" / entry.name).symlink_to(entry)
    text = (ROOT / "shell/services/SessionResume.qml").read_text()
    text, compositor = re.subn(r"\bCompositor\b", "ResumeStage", text)
    text, launches = re.subn(r"\bApps\.(launch|openDetached|runCommands)\b", r"ResumeStage.\1", text)
    check("the stage replaces what it must", compositor > 10 and launches == 6, (compositor, launches))
    (cfg / "services/SessionResume.qml").write_text(text)
    shutil.copy(HERE / "ResumeStage.qml", cfg / "services")
    (cfg / "services/qmldir").write_text((ROOT / "shell/services/qmldir").read_text() + "\nsingleton ResumeStage 1.0 ResumeStage.qml\n")
    shutil.copy(HERE / "resume.qml", cfg / "shell.qml")
    apps = tmp / "home/.local/share/applications"
    apps.mkdir(parents=True)
    for ident, name in (("org.grassfield.Files", "Files"), ("org.grassfield.Preview", "Preview"), ("org.example.Web", "Web")):
        (apps / f"{ident}.desktop").write_text(f"[Desktop Entry]\nType=Application\nName={name}\nExec=true\nIcon={ident}\n")


def main():
    work = ROOT / ".dev"
    work.mkdir(exist_ok=True)
    tmp = Path(tempfile.mkdtemp(prefix="connect-resume-", dir=work))
    qs = None
    try:
        for name in ("runtime", "home", "state", "config", "cfg", "fake"):
            (tmp / name).mkdir(mode=0o700)
        stage(tmp)
        fake = tmp / "fake"
        (fake / "do").touch()
        (tmp / "screens.json").write_text(json.dumps({"screens": [{"name": "OFF-1", "x": 0, "y": 0, "width": 1920, "height": 1080,
                                                                   "logicalDpi": 96, "logicalBaseDpi": 96, "dpr": 1}]}))
        folder = tmp / "runtime/connect"
        env = {"PATH": os.environ["PATH"], "HOME": str(tmp / "home"), "XDG_RUNTIME_DIR": str(tmp / "runtime"), "GRASSFIELD_DEV": "1",
               "XDG_DATA_HOME": str(tmp / "home/.local/share"), "XDG_DATA_DIRS": "/usr/share", "QS_NO_RELOAD_POPUP": "1",
               "GRASSFIELD_STATE_HOME": str(tmp / "state"), "GRASSFIELD_CONFIG_HOME": str(tmp / "config"),
               "GRASSFIELD_CONNECT_SOCKET": str(folder / "connect.sock"), "CONNECT_FAKE": str(fake),
               "QT_QPA_PLATFORM": f"offscreen:configfile={tmp}/screens.json", "QML_IMPORT_PATH": f"{ROOT}/ui:{ROOT}/.dev/build/qml",
               "GRASSFIELD_TRANSLATIONS_DIR": f"{ROOT}/.dev/translations", "GRASSFIELD_LANG": os.environ.get("GRASSFIELD_LANG", "en")}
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

        seen("the shell starts", lambda s: True, 30)
        end = time.monotonic() + 10
        while not folder.is_dir() and time.monotonic() < end:
            time.sleep(0.02)
        time.sleep(0.5)
        service = Service(folder)
        service.start()
        service.asked()  # hello
        service.asked()  # lock
        both = [device(LAPTOP, "Study", "desktop", can=["files", "session"]), device(OTHER, "Phone", can=["files"])]
        service.state(*both)
        seen("the devices", lambda s: s["devices"] == 2)

        # What is open here is told when it is asked for.
        service.send(type="windows", id=KEY)
        check("nothing is open", service.asked() == {"type": "windows", "id": KEY, "desktops": []})
        do("name", 2, "Mail")
        do("window", "org.grassfield.Files", "Budget", 2)
        do("window", "org.example.Web", "Grassfield", 1)
        do("window", "org.grassfield.Preview.Glance", "photo.png", 1)
        seen("an app that says what it shows goes on elsewhere, on a computer that takes it", lambda s: s["targets"] == [["Budget", ["Study"]], ["Grassfield", []], ["photo.png", []]] and s["names"] == {"2": "Mail"})
        service.send(type="windows", id=KEY)
        told = service.asked()
        check("the desktops in order, by their name, without the quick look", told == {"type": "windows", "id": KEY, "desktops": [
            {"name": "", "windows": [{"app": "org.example.Web", "name": "Web", "title": "Grassfield", "pid": 4242, "url": ""}]},
            {"name": "Mail", "windows": [{"app": "org.grassfield.Files", "name": "Files", "title": "Budget", "pid": 4242, "url": ""}]}]}, told)
        do("continue", LAPTOP, "Budget")
        ask = service.asked()
        check("Continue on", ask and ask["type"] == "continue" and ask["device"] == LAPTOP and ask["window"] == {"app": "org.grassfield.Files", "name": "Files", "title": "Budget", "pid": 4242, "url": ""}, ask)
        do("continue", OTHER, "Budget")
        check("not on a device that is no computer of ours", service.silent())

        # A computer that does not share its session says how to.
        do("start", LAPTOP)
        ask = service.asked()
        check("the session is asked for", ask and ask["type"] == "ask-session" and ask["device"] == LAPTOP and ask["seq"] > 0, ask)
        seen("the panel waits", lambda s: s["open"] == "resume" and s["phase"] == "asking")
        service.send(type="answer", seq=ask["seq"], error="closed")
        seen("not shared", lambda s: "Allow it there, in Settings" in s["reason"] and "Study" in s["reason"] and [b[0] for b in s["buttons"]] == ["Close"])
        do("start", LAPTOP)
        ask = service.asked()
        service.send(type="answer", seq=ask["seq"], error="silent")
        seen("no answer", lambda s: "did not answer" in s["reason"])
        service.send(type="session", device=LAPTOP, id=KEY, desktops=ITEMS)
        time.sleep(0.3)
        check("a list that comes too late is not shown", states[-1]["rows"] == [], states[-1])

        # The list, its check boxes and its keys.
        do("start", LAPTOP)
        ask = service.asked()
        service.send(type="session", device=OTHER, id=KEY, desktops=ITEMS)
        service.send(type="session", device=LAPTOP, id=KEY, desktops=ITEMS)
        service.send(type="answer", seq=ask["seq"], error="")
        got = seen("the list", lambda s: s["phase"] == "listed" and len(s["rows"]) == 7)
        check("by desktop, with what becomes of each", got["rows"] == [
            ["Work"], ["report.pdf", "Preview · Copied here, 2.4 MB", True, True], ["Grassfield", "Web", True, True], ["Paint", "Not installed on this computer", False, False],
            ["Desktop 2"], ["Budget", "Files · This folder isn’t on this computer", False, False], ["Web", "", True, True]], got["rows"])
        got = seen("its two buttons", lambda s: [b[0] for b in s["buttons"]] == ["Cancel", "Open"])
        check("side by side", got["buttons"][0][1] == 0 and got["buttons"][1][1] > 30, got["buttons"])
        if os.environ.get("RESUME_SHOT"):
            do("shot", os.environ["RESUME_SHOT"])
            time.sleep(1)
        do("click", "Paint")
        do("key", " ")
        seen("Space unticks the first one", lambda s: s["chosen"] == [1, 4])
        do("key", " ")
        do("click", "Grassfield")
        seen("a click ticks too", lambda s: s["chosen"] == [0, 4])
        do("click", "Grassfield")
        seen("and again", lambda s: s["chosen"] == [0, 1, 4])
        do("key", "\r")
        ask = service.asked()
        check("Return opens what is ticked", ask and ask["type"] == "take" and ask["device"] == LAPTOP and ask["id"] == KEY and ask["items"] == [0, 1, 4], ask)
        seen("the panel closes", lambda s: s["open"] == "")

        # Each thing opens, and its window goes to its desktop.
        what = {"type": "open", "device": LAPTOP, "id": KEY, "path": "", "url": "", "page": 0, "safe": False}
        service.send(**{**what, "item": 1, "kind": "url", "app": "org.example.Web", "url": "https://grassfield.org/"})
        service.send(**{**what, "item": 4, "kind": "app", "app": "org.example.Web"})
        seen("a page, an app", lambda s: s["started"] == [["xdg-open", "https://grassfield.org/"], ["launch", "org.example.Web"]])
        do("window", "org.example.Web", "Grassfield again")
        got = seen("its window goes to a desktop of that name", lambda s: s["moved"] == [["Grassfield again", 3]] and s["names"].get("3") == "Work")
        do("window", "org.example.Web", "New Tab")
        do("window", "org.example.Web", "Mine")
        # Of the app of the document that is still to come, and opened by the person meanwhile.
        do("window", "org.grassfield.Preview", "mine.pdf")
        do("lock", True)
        service.asked()
        service.send(**{**what, "item": 0, "kind": "file", "app": "org.grassfield.Preview", "path": "/home/a/Downloads/report.pdf", "page": 12, "safe": True})
        time.sleep(0.4)
        check("nothing opens while the session is locked", len(states[-1]["started"]) == 2, states[-1]["started"])
        check("what has no name stays on the desktop shown, and a window nobody waited for too", states[-1]["moved"] == [["Grassfield again", 3]], states[-1]["moved"])
        do("lock", False)
        service.asked()
        seen("the document, at its page, when it is unlocked", lambda s: s["started"][-1] == ["grassfield-preview", "--page", "12", "--", "/home/a/Downloads/report.pdf"])
        do("window", "org.grassfield.Preview", "report.pdf")
        got = seen("with the others of its desktop", lambda s: s["moved"][-1] == ["report.pdf", 3])
        check("and nothing else of that app", got["moved"] == [["Grassfield again", 3], ["report.pdf", 3]], got["moved"])

        # What another computer offered, clicked in its notice: on the desktop shown. No program of its choice.
        offer = {**what, "id": "", "item": -1, "kind": "file", "app": "org.example.Web"}
        service.send(**{**offer, "path": "/home/a/Downloads/run.sh"})
        seen("a file that may be a program is shown, not opened", lambda s: s["started"][-1] == ["grassfield-files", "--", "/home/a/Downloads/run.sh"])
        service.send(**{**offer, "path": "/home/a/Downloads/song.ogg", "safe": True})
        seen("another document opens with the app chosen here", lambda s: s["started"][-1] == ["xdg-open", "/home/a/Downloads/song.ogg"])
        service.send(**{**offer, "kind": "folder", "app": "org.grassfield.Files", "path": "/home/a/Budget"})
        seen("a folder", lambda s: s["started"][-1] == ["xdg-open", "/home/a/Budget"])
        do("window", "org.grassfield.Files", "Budget")
        time.sleep(0.4)
        check("which stays where it opens", states[-1]["moved"][-1] == ["report.pdf", 3], states[-1]["moved"])
        service.send(**{**offer, "kind": "app", "app": "com.nowhere.Paint"})
        service.send(**{**offer, "path": "-rf"})
        time.sleep(0.4)
        check("an app that is not here starts nothing", len(states[-1]["started"]) == 6, states[-1]["started"])
        service.stop()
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
        print("FAIL: connect_resume " + failure)
    if not failures:
        print("PASS: connect_resume Continue on and Resume Its Session in the shell (what is told, the panel, what opens and where)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
