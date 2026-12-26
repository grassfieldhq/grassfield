#!/usr/bin/env python3
"""tests/shell/qt_text_size.sh: a Settings portal that answers a light appearance and the text size argv[1], then announces argv[2] once
the file argv[3] exists (the probe has said its first sizes). On the test's private bus only."""
import os
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

SETTINGS = "org.freedesktop.portal.Settings"
INTERFACE = "org.gnome.desktop.interface"


class Portal(dbus.service.Object):
    @dbus.service.method(SETTINGS, in_signature="as", out_signature="a{sa{sv}}")
    def ReadAll(self, _namespaces):
        return {"org.freedesktop.appearance": {"color-scheme": dbus.UInt32(2)}, INTERFACE: {"text-scaling-factor": dbus.Double(float(sys.argv[1]))}}

    @dbus.service.signal(SETTINGS, signature="ssv")
    def SettingChanged(self, namespace, key, value):
        pass


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.freedesktop.portal.Desktop", bus)
portal = Portal(bus, "/org/freedesktop/portal/desktop")


def announce():
    if not os.path.exists(sys.argv[3]):
        return True
    portal.SettingChanged(INTERFACE, "text-scaling-factor", dbus.Double(float(sys.argv[2])))
    return False


GLib.timeout_add(100, announce)
print("ready", flush=True)
GLib.MainLoop().run()
