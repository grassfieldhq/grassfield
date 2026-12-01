#!/usr/bin/python3 -I
# A fake Hyprland for tests/shell/title_events.sh (Python's standard library only): one output, one window, its request socket
# answering the JSON queries of Quickshell's Hyprland module and logging each request, its event socket sending, once the probe
# connected and settled, `openwindow` for the window then STORM `windowtitlev2` events 50 ms apart ("Title 1" ... "Title N").
# The log has a "storm" line before the first title event and an "end" line one second after the last.
#   fakehypr.py INSTANCE_DIR LOG STORM
import json, os, socket, sys, threading, time

base, log, storm = sys.argv[1], sys.argv[2], int(sys.argv[3])
lock = threading.Lock()
ADDR = "5a5a5a5a5a5a"
MON = [{"id": 0, "name": "OFF-1", "description": "Offscreen", "make": "", "model": "", "serial": "", "width": 1920, "height": 1080,
        "refreshRate": 60.0, "x": 0, "y": 0, "activeWorkspace": {"id": 1, "name": "1"}, "specialWorkspace": {"id": 0, "name": ""},
        "reserved": [0, 0, 0, 0], "scale": 1.0, "transform": 0, "focused": True, "dpmsStatus": True, "vrr": False,
        "disabled": False, "availableModes": ["1920x1080@60.00Hz"]}]
WS = [{"id": 1, "name": "1", "monitor": "OFF-1", "monitorID": 0, "windows": 1, "hasfullscreen": False, "lastwindow": "0x" + ADDR,
       "lastwindowtitle": "", "ispersistent": False}]
title = ["Start"]


def client():
    return {"address": "0x" + ADDR, "mapped": True, "hidden": False, "at": [100, 100], "size": [800, 600],
            "workspace": {"id": 1, "name": "1"}, "floating": True, "monitor": 0, "class": "foot", "title": title[0],
            "initialClass": "foot", "initialTitle": "Start", "pid": 4242, "xwayland": False, "pinned": False, "fullscreen": 0,
            "fullscreenClient": 0, "grouped": [], "tags": [], "swallowing": "0x0", "focusHistoryID": 0, "inhibitingIdle": False}


def note(what):
    with lock, open(log, "a") as f:
        f.write(what + "\n")


def answer(req):
    r = req.strip()
    if "/" in r.split(" ")[0]:
        r = r.split("/", 1)[1]
    cmd = r.split(" ")[0]
    note("request " + cmd)
    if cmd == "monitors":
        return json.dumps(MON)
    if cmd == "workspaces":
        return json.dumps(WS)
    if cmd == "activeworkspace":
        return json.dumps(WS[0])
    if cmd == "clients":
        return json.dumps([client()])
    if cmd == "activewindow":
        return json.dumps(client())
    if cmd in ("devices", "layers", "binds", "globalshortcuts", "instances", "configerrors"):
        return "[]" if cmd != "devices" else json.dumps({"mice": [], "keyboards": [], "tablets": [], "touch": [], "switches": []})
    if cmd == "getoption":
        return json.dumps({"option": r[10:], "int": 0, "set": False})
    return "ok"


def serve_requests():
    s = socket.socket(socket.AF_UNIX)
    s.bind(os.path.join(base, ".socket.sock"))
    s.listen(64)
    while True:
        c, _ = s.accept()
        try:
            c.settimeout(2)
            c.sendall(answer(c.recv(65536).decode(errors="replace")).encode())
        except OSError:
            pass
        finally:
            c.close()


def serve_events():
    s = socket.socket(socket.AF_UNIX)
    s.bind(os.path.join(base, ".socket2.sock"))
    s.listen(4)
    c, _ = s.accept()
    time.sleep(3)
    c.sendall(("openwindow>>%s,1,foot,Start\n" % ADDR).encode())
    time.sleep(1.5)
    note("storm")
    for i in range(1, storm + 1):
        title[0] = "Title %d" % i
        c.sendall(("windowtitlev2>>%s,Title %d\n" % (ADDR, i)).encode())
        time.sleep(0.05)
    time.sleep(1)
    note("end")
    while True:
        time.sleep(60)


threading.Thread(target=serve_events, daemon=True).start()
serve_requests()
