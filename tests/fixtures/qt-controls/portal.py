#!/usr/bin/env python3
"""tests/integration/qt_controls.sh: a stand-in Settings portal for a Qt application on a private bus. Arguments and, later, lines on the standard
input are the settings: color-scheme=1 contrast=1 reduced-motion=1 accent=27723F text-scale=1.3. Each line is announced as the portal does."""
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

NAME, PATH, SETTINGS = "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.Settings"
APPEARANCE, INTERFACE = "org.freedesktop.appearance", "org.gnome.desktop.interface"
XML = f"""<node><interface name="{SETTINGS}">
<method name="ReadAll"><arg type="as" direction="in"/><arg type="a{{sa{{sv}}}}" direction="out"/></method>
<method name="ReadOne"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="out"/></method>
<signal name="SettingChanged"><arg type="s"/><arg type="s"/><arg type="v"/></signal>
<property name="version" type="u" access="read"/></interface>
<interface name="org.freedesktop.portal.FileChooser"><property name="version" type="u" access="read"/></interface></node>"""
VALUES = {APPEARANCE: {"color-scheme": GLib.Variant("u", 2)}, INTERFACE: {}}


def put(word):
    """One word of the command line, kept: (namespace, key, value)."""
    key, _, value = word.partition("=")
    if key == "accent":
        entry = APPEARANCE, "accent-color", GLib.Variant("(ddd)", tuple(int(value[i:i + 2], 16) / 255 for i in (0, 2, 4)))
    elif key == "text-scale":
        entry = INTERFACE, "text-scaling-factor", GLib.Variant("d", float(value))
    else:
        entry = APPEARANCE, key, GLib.Variant("u", int(value))
    VALUES[entry[0]][entry[1]] = entry[2]
    return entry


def call(_conn, _sender, _path, _interface, method, params, invocation):
    if method == "ReadAll":
        invocation.return_value(GLib.Variant("(a{sa{sv}})", (VALUES,)))
        return
    namespace, key = params.unpack()
    if key in VALUES.get(namespace, {}):
        invocation.return_value(GLib.Variant("(v)", (VALUES[namespace][key],)))
    else:
        invocation.return_dbus_error("org.freedesktop.portal.Error.NotFound", "not found")


def announce(channel, _condition, conn):
    line = channel.readline()
    for word in line.split():
        conn.emit_signal(None, PATH, SETTINGS, "SettingChanged", GLib.Variant("(ssv)", put(word)))
    return bool(line)


for argument in sys.argv[1:]:
    put(argument)
loop = GLib.MainLoop()
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
for served in Gio.DBusNodeInfo.new_for_xml(XML).interfaces:
    bus.register_object(PATH, served, call, lambda *_: GLib.Variant("u", 2), None)
GLib.io_add_watch(sys.stdin, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, announce, bus)
Gio.bus_own_name_on_connection(bus, NAME, Gio.BusNameOwnerFlags.DO_NOT_QUEUE, lambda *_: print("ready", flush=True), lambda *_: loop.quit())
loop.run()
