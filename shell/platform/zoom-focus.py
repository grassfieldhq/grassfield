#!/usr/bin/python3 -I
"""Where the keyboard is in the apps, for the screen zoom (shell/platform/Zoom.qml, docs/specs/settings.md, Accessibility > Zoom).

Runs only while the zoom is on: a person who types must see what they type, and Hyprland's zoom follows the pointer alone. The apps say
where their focus and their text cursor are on the accessibility bus (AT-SPI: every toolkit has it), as they do for a screen reader.
Prints one line for each, in the pixels of its window:
  <x> <y> <width> <height>
the text cursor when the app gives it, else the control that has the focus. No text, name or window title is read or printed.

The accessibility switch of the session (org.a11y.Status IsEnabled) is turned on meanwhile and put back at the end. Ends with the
shell (its stdin closes) or on SIGTERM. Exit status: 3 when the accessibility bus or python-gobject is not there.
"""
import signal
import sys

try:
    from gi.repository import Gio, GLib
except (ImportError, ValueError):
    sys.exit(3)

ATSPI = "org.a11y.atspi."
STATUS = ("org.a11y.Bus", "/org/a11y/bus")
WINDOW = 1  # AT-SPI's coordinate type: relative to the window
CALL_MS = 300
FLAGS = Gio.DBusCallFlags.NO_AUTO_START
loop = GLib.MainLoop()


def call(bus, name, path, iface, method, args, reply, done):
    """An asynchronous call; done(value or None). An app that does not answer costs nothing but its own answer."""
    def finish(source, result):
        try:
            done(source.call_finish(result).unpack())
        except GLib.Error:
            done(None)
    bus.call(name, path, iface, method, args, GLib.VariantType(reply), FLAGS, CALL_MS, None, finish)


class Follower:
    def __init__(self, bus):
        self.bus = bus
        self.turn = 0
        self.last = ""

    def say(self, turn, box):
        # Only the newest event counts: an older answer that comes late is dropped.
        if turn != self.turn or box is None:
            return
        x, y, w, h = box
        if w < 0 or h <= 0 or w > 20000 or h > 20000 or abs(x) > 20000 or abs(y) > 20000:
            return
        line = "%d %d %d %d" % (x, y, w, h)
        if line != self.last:
            self.last = line
            print(line, flush=True)

    def control(self, turn, name, path):
        call(self.bus, name, path, ATSPI + "Component", "GetExtents", GLib.Variant("(u)", (WINDOW,)), "((iiii))",
             lambda v: self.say(turn, v[0] if v else None))

    def cursor(self, turn, name, path, offset):
        def got(v):
            if v and v[3] > 0:
                self.say(turn, (v[0], v[1], v[2], v[3]))
            else:
                self.control(turn, name, path)
        # At the end of the text there is no character: the one before it.
        call(self.bus, name, path, ATSPI + "Text", "GetCharacterExtents", GLib.Variant("(iu)", (max(0, offset - 1), WINDOW)), "(iiii)", got)

    def event(self, bus, sender, path, iface, signal_name, args):
        value = args.unpack()
        if len(value) < 3 or sender is None:
            return
        detail, one = value[0], value[1]
        if signal_name == "StateChanged":
            if detail != "focused" or one != 1:
                return
            self.turn += 1
            turn = self.turn
            call(self.bus, sender, path, "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", (ATSPI + "Text", "CaretOffset")), "(v)",
                 lambda v: self.cursor(turn, sender, path, v[0]) if v and isinstance(v[0], int) and v[0] >= 0 else self.control(turn, sender, path))
        elif signal_name == "TextCaretMoved":
            self.turn += 1
            self.cursor(self.turn, sender, path, one)


def main():
    try:
        session = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        address = session.call_sync(*STATUS, "org.a11y.Bus", "GetAddress", None, GLib.VariantType("(s)"), Gio.DBusCallFlags.NONE, 3000, None).unpack()[0]
        flags = Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION
        bus = Gio.DBusConnection.new_for_address_sync(address, flags, None, None)
    except GLib.Error:
        return 3

    def switch(on):
        session.call_sync(*STATUS, "org.freedesktop.DBus.Properties", "Set",
                          GLib.Variant("(ssv)", ("org.a11y.Status", "IsEnabled", GLib.Variant("b", on))), None, Gio.DBusCallFlags.NONE, 3000, None)
    was = True
    try:
        was = session.call_sync(*STATUS, "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", ("org.a11y.Status", "IsEnabled")),
                                GLib.VariantType("(v)"), Gio.DBusCallFlags.NONE, 3000, None).unpack()[0]
        if not was:
            switch(True)
    except GLib.Error:
        pass

    follower = Follower(bus)
    for name in ("StateChanged", "TextCaretMoved"):
        bus.signal_subscribe(None, ATSPI + "Event.Object", name, None, None, Gio.DBusSignalFlags.NONE, follower.event)
    for event in ("object:state-changed:focused", "object:text-caret-moved"):
        bus.call(ATSPI + "Registry", "/org/a11y/atspi/registry", ATSPI + "Registry", "RegisterEvent", GLib.Variant("(s)", (event,)), None,
                 Gio.DBusCallFlags.NONE, 3000, None, None)
    for number in (signal.SIGTERM, signal.SIGINT):
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, number, loop.quit)
    # The shell holds the other end of stdin: when it ends, this ends.
    GLib.io_add_watch(0, GLib.PRIORITY_DEFAULT, GLib.IOCondition.HUP | GLib.IOCondition.ERR, lambda *a: loop.quit())
    loop.run()
    if not was:
        try:
            switch(False)
        except GLib.Error:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
