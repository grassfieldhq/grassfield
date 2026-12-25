"""The menu bridge on a private bus, with a notification server, applications and a shell of this test's own (app_pictures.sh)."""
import json
import os
import socket
import struct
import subprocess
import sys
import tempfile
import time
import zlib

from gi.repository import Gio, GLib

ADDRESS = os.environ["DBUS_SESSION_BUS_ADDRESS"]
failed = False


def check(what, ok, why=""):
    global failed
    print(("PASS " if ok else "FAIL ") + what + ("" if ok else ": %s" % (why,)))
    failed = failed or not ok


def connection():
    return Gio.DBusConnection.new_for_address_sync(
        ADDRESS, Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)


def spin(until, seconds=6):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        while GLib.MainContext.default().iteration(False):
            pass
        r = until()
        if r:
            return r
        time.sleep(0.01)
    return until()


class Shell:
    """The shell's end of the socket: the lines it got."""

    def __init__(self, path):
        self.lines, self.rest = [], b""
        self.s = socket.socket(socket.AF_UNIX)
        self.s.connect(path)
        self.s.setblocking(False)

    def read(self):
        try:
            while True:
                data = self.s.recv(65536)
                if not data:
                    break
                self.rest += data
        except BlockingIOError:
            pass
        *whole, self.rest = self.rest.split(b"\n")
        self.lines += [json.loads(line) for line in whole]
        return self.lines

    def last(self, kind, **like):
        found = [m for m in self.read() if m["type"] == kind and all(m[k] == v for k, v in like.items())]
        return found[-1] if found else None


def pixels(path):
    """Width, height and the first pixel of one of the bridge's PNG files."""
    data = open(path, "rb").read()
    width, height = struct.unpack(">II", data[16:24])
    at = data.index(b"IDAT")
    raw = zlib.decompress(data[at + 4:at + 4 + struct.unpack(">I", data[at - 4:at])[0]])
    return width, height, tuple(raw[1:5])


SERVER = Gio.DBusNodeInfo.new_for_xml("""<node><interface name="org.freedesktop.Notifications"><method name="Notify">
<arg type="s" direction="in"/><arg type="u" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/>
<arg type="as" direction="in"/><arg type="a{sv}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="out"/></method></interface></node>""")
ITEM = Gio.DBusNodeInfo.new_for_xml("""<node><interface name="org.kde.StatusNotifierItem">
<property name="Id" type="s" access="read"/><property name="Status" type="s" access="read"/><property name="IconName" type="s" access="read"/>
<property name="IconPixmap" type="a(iiay)" access="read"/><signal name="NewIcon"/></interface></node>""")


class Server:
    """A notification server: gives ids from `first` on."""

    def __init__(self, first):
        self.bus, self.next = connection(), first
        self.bus.register_object("/org/freedesktop/Notifications", SERVER.interfaces[0], self.call, None, None)
        self.bus.call_sync("org.freedesktop.DBus", "/", "org.freedesktop.DBus", "RequestName", GLib.Variant("(su)", ("org.freedesktop.Notifications", 0)), None, 0, -1, None)

    def call(self, _bus, _sender, _path, _iface, _method, args, invocation):
        given = args.unpack()[1]
        if given == 0:
            self.next += 1
            given = self.next
        invocation.return_value(GLib.Variant("(u)", (given,)))


def notify(bus, hints, replaces=0):
    got = []
    bus.call("org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify",
             GLib.Variant("(susssasa{sv}i)", ("app", replaces, "", "Title", "A text", ["default", "Open"], hints, -1)), None, 0, -1, None,
             lambda b, r: got.append(b.call_finish(r).unpack()[0]))
    spin(lambda: got)
    return got[0]


def image(width, height, stride, alpha, bits, channels, data):
    return GLib.Variant("(iiibiiay)", (width, height, stride, alpha, bits, channels, data))


class App:
    """An application with status items, on a connection of its own."""

    def __init__(self):
        self.bus, self.props = connection(), {}

    def item(self, path, **props):
        self.props[path] = props
        self.bus.register_object(path, ITEM.interfaces[0], None, lambda _b, _s, p, _i, name: self.get(p, name), None)
        self.bus.call_sync("org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", "org.kde.StatusNotifierWatcher", "RegisterStatusNotifierItem",
                           GLib.Variant("(s)", (path,)), None, 0, 5000, None)
        return self.bus.get_unique_name() + path

    def get(self, path, name):
        p = self.props[path]
        return {"Id": GLib.Variant("s", p.get("id", "")), "Status": GLib.Variant("s", "Active"), "IconName": GLib.Variant("s", p.get("name", "")),
                "IconPixmap": GLib.Variant("a(iiay)", p.get("pixmaps", []))}[name]

    def change(self, path, **props):
        self.props[path].update(props)
        self.bus.emit_signal(None, path, "org.kde.StatusNotifierItem", "NewIcon", None)

    def leave(self):
        self.bus.close_sync(None)


def main(bridge):
    work = tempfile.mkdtemp(prefix="gf-app-pictures-")
    sock = os.path.join(work, "bridge.sock")
    env = {k: v for k, v in os.environ.items() if k not in ("GRASSFIELD_SESSION",)}
    env.update(GRASSFIELD_DEV="1", GRASSFIELD_MENU_BRIDGE_SOCKET=sock)
    log = open(os.path.join(work, "log"), "w+")
    run = subprocess.Popen([bridge], env=env, stdout=log, stderr=log)
    try:
        spin(lambda: os.path.exists(sock))
        time.sleep(0.2)
        shell = Shell(sock)
        app = connection()

        # ---- notifications ----
        server = Server(first=40)
        time.sleep(0.5)
        red = bytes([200, 10, 20, 255]) * 9
        n = notify(app, {"image-data": image(3, 3, 12, True, 8, 4, red), "urgency": GLib.Variant("y", 1)})
        got = spin(lambda: shell.last("picture", notification=n))
        check("a notification's picture is a PNG the bridge made", got and pixels(got["file"]) == (3, 3, (200, 10, 20, 255)), got)
        check("  in a directory nobody else reads", os.stat(os.path.dirname(got["file"])).st_mode & 0o777 == 0o700)
        n = notify(app, {"image-data": image(4000, 4000, 16000, True, 8, 4, b"x" * 64)})
        got = spin(lambda: shell.last("picture", notification=n))
        check("one announced larger than its data is refused (A10-10)", got and got["file"] == "", got)
        n = notify(app, {"icon_data": image(1, 1, 4, True, 8, 4, b"\0" * 4), "image_data": image(300, 300, 1200, True, 8, 4, b"x" * 64)})
        got = spin(lambda: shell.last("picture", notification=n))
        check("  a small one too, whatever the hint's name", got and got["file"] == "", got)
        before = len(shell.read())
        plain = notify(app, {"image-path": GLib.Variant("s", "/tmp/a.png"), "image-data": GLib.Variant("s", "no picture")})
        n = notify(app, {"image_data": image(600, 300, 1800, False, 8, 3, b"\x01\x02\x03" * 180000)}, replaces=n)
        got = spin(lambda: shell.last("picture", notification=n) if shell.last("picture", notification=n)["file"] else None)
        check("a replaced notification gets its new picture, made small", got and pixels(got["file"]) == (256, 128, (1, 2, 3, 255)), got)
        said = [m for m in shell.read()[before:] if m["type"] == "picture" and m["notification"] == plain]
        check("a notification whose hint is no picture shows none", all(m["file"] == "" for m in said), said)
        # The server starts again (the shell did): its new name is watched.
        server.bus.close_sync(None)
        server = Server(first=7)
        time.sleep(0.5)
        n = notify(app, {"image-data": image(3, 3, 12, True, 8, 4, red)})
        check("after the server came back, too", bool(spin(lambda: shell.last("picture", notification=n))) and n == 8, n)

        # ---- status items ----
        def items():
            r = app.call_sync("org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", "org.freedesktop.DBus.Properties", "Get",
                              GLib.Variant("(ss)", ("org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems")), None, 0, 5000, None)
            return r.unpack()[0]
        gone = []
        app.signal_subscribe(None, "org.kde.StatusNotifierWatcher", "StatusNotifierItemUnregistered", None, None, 0,
                             lambda *a: gone.append(a[5].unpack()[0]))
        # Enough connections that two of their names begin alike (:1.2 and :1.21).
        apps = [App() for _ in range(24)]
        names = [a.bus.get_unique_name() for a in apps]
        short, long = next((s, m) for s in names for m in names if s != m and m.startswith(s)) if any(
            s != m and m.startswith(s) for s in names for m in names) else (None, None)
        if short is None:
            # Their numbers all have the same length: more until one is ten times another.
            while not any(m != s and m.startswith(s) for s in names for m in names[-1:]):
                apps.append(App())
                names.append(apps[-1].bus.get_unique_name())
            long = names[-1]
            short = next(s for s in names if long != s and long.startswith(s))
        first, second = apps[names.index(short)], apps[names.index(long)]
        a = first.item("/one", id="same", pixmaps=[(2, 2, bytes([255, 1, 2, 3]) * 4)])
        b = first.item("/two", id="named", name="mail-unread")
        c = second.item("/one", id="same", pixmaps=[(4000, 4000, b"x" * 64)])
        spin(lambda: len(items()) == 3)
        check("the bridge keeps the list of the status items", items() == [a, b, c], items())
        got = spin(lambda: (shell.last("tray") if len((shell.last("tray") or {"items": []})["items"]) == 2 else None))
        check("the items drawn from pixels, in order", got and [i["id"] for i in got["items"]] == ["same", "same"], got)
        check("  the first one's picture, checked", got and pixels(got["items"][0]["picture"]) == (2, 2, (1, 2, 3, 255)), got)
        check("  the malformed one has none (A10-10)", got and got["items"][1]["picture"] == "", got)
        second.change("/one", pixmaps=[(1, 1, bytes([128, 9, 8, 7])), (64, 64, bytes([255, 5, 5, 5]) * 4096), (100, 100, b"short")])
        got = spin(lambda: next((i for i in [shell.last("tray")["items"][1]] if i["picture"]), None))
        check("a new icon of a whole size", got and pixels(got["picture"]) == (64, 64, (5, 5, 5, 255)), got)
        first.leave()
        spin(lambda: len(gone) == 2)
        check("an application that quits takes its items, each one told (A4-40)", sorted(gone) == [a, b], gone)
        check("  and no other's, whatever its name begins with", items() == [c], items())
        got = spin(lambda: shell.last("tray") if len(shell.last("tray")["items"]) == 1 else None)
        check("  and the shell hears of it", bool(got), shell.last("tray"))
        again = Shell(sock)
        shell.s.close()
        time.sleep(0.2)
        again = Shell(sock)
        got = spin(lambda: again.last("tray"))
        check("a shell that connects gets the items at once", got and len(got["items"]) == 1, got)
        # An application that is busy at its start: its item registers, and answers only later than one call waits.
        busy = App()
        busy.item("/one", id="busy", pixmaps=[(2, 2, bytes([255, 7, 7, 7]) * 4)])
        end = time.monotonic() + 4.5
        while time.monotonic() < end:
            time.sleep(0.1)  # its connection is not served meanwhile
        got = spin(lambda: next((i for i in (again.last("tray") or {"items": []})["items"] if i["id"] == "busy" and i["picture"]), None), 12)
        check("an item whose application is busy at its start gets its picture later", bool(got), again.last("tray"))
        busy.leave()
        second.leave()
        spin(lambda: not items())
        check("the bridge runs", run.poll() is None)
        run.terminate()
        run.wait(5)
        check("stopped, it leaves no picture", not [d for d in os.listdir(work) if d.startswith("bridge.sock.") and os.path.isdir(os.path.join(work, d))], os.listdir(work))
    finally:
        run.kill()
        log.seek(0)
        if failed:
            print(log.read())
        subprocess.run(["rm", "-rf", "--", work], check=False)
    return 1 if failed else 0


sys.exit(main(sys.argv[1]))
