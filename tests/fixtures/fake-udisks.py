#!/usr/bin/env python3
"""A stand-in for udisks2 with one locked volume, on the bus DBUS_SYSTEM_BUS_ADDRESS names (tests only, a private bus).

/dev/sdb1 is encrypted and labelled "Vault"; the passphrase given as the first argument unlocks it and /dev/dm-1 appears, which mounts on
/run/media/test/Vault. Each call is written to standard output, a passphrase never.
"""
import sys

from gi.repository import Gio, GLib

ROOT = "/org/freedesktop/UDisks2"
BLOCK = ROOT + "/block_devices/"
MOUNT_POINT = "/run/media/test/Vault"
XML = """<node>
<interface name="org.freedesktop.DBus.ObjectManager"><method name="GetManagedObjects"><arg type="a{oa{sa{sv}}}" direction="out"/></method>
<signal name="InterfacesAdded"><arg type="o"/><arg type="a{sa{sv}}"/></signal></interface>
<interface name="org.freedesktop.UDisks2.Encrypted"><method name="Unlock"><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/></method></interface>
<interface name="org.freedesktop.UDisks2.Filesystem"><method name="Mount"><arg type="a{sv}" direction="in"/><arg type="s" direction="out"/></method></interface>
<interface name="org.freedesktop.UDisks2.Manager"><property name="Version" type="s" access="read"/></interface>
</node>"""
IFACES = {i.name: i for i in Gio.DBusNodeInfo.new_for_xml(XML).interfaces}


def path(text):
    return GLib.Variant("ay", text.encode() + b"\0")


def block(device, usage, kind, label, backing="/"):
    s, b, o = (lambda t: lambda v: GLib.Variant(t, v))("s"), (lambda v: GLib.Variant("b", v)), (lambda v: GLib.Variant("o", v))
    return {"Device": path(device), "PreferredDevice": path(device), "Symlinks": GLib.Variant("aay", []), "IdUsage": s(usage), "IdType": s(kind), "IdLabel": s(label),
            "IdUUID": s("1234"), "HintIgnore": b(False), "HintSystem": b(False), "HintAuto": b(True), "HintName": s(""), "HintIconName": s(""), "ReadOnly": b(False),
            "Size": GLib.Variant("t", 64000000000), "Drive": o(ROOT + "/drives/stick"), "CryptoBackingDevice": o(backing), "Id": s("")}


objects = {
    ROOT + "/Manager": {"org.freedesktop.UDisks2.Manager": {"Version": GLib.Variant("s", "2.10.1")}},
    ROOT + "/drives/stick": {"org.freedesktop.UDisks2.Drive": {"Removable": GLib.Variant("b", True), "Ejectable": GLib.Variant("b", True), "CanPowerOff": GLib.Variant("b", True)}},
    BLOCK + "sdb1": {"org.freedesktop.UDisks2.Block": block("/dev/sdb1", "crypto", "crypto_LUKS", "Vault"),
                     "org.freedesktop.UDisks2.Encrypted": {"CleartextDevice": GLib.Variant("o", "/")}},
}


def tree():
    return GLib.Variant("(a{oa{sa{sv}}})", (objects,))


def called(bus, sender, where, interface, method, parameters, invocation):
    if method == "GetManagedObjects":
        invocation.return_value(tree())
        return
    print(method, where.rsplit("/", 1)[1], flush=True)
    if method == "Unlock":
        # udiskie hands a prompt's answer over as the contents of a key file.
        passphrase, options = parameters.unpack()
        if (bytes(options["keyfile_contents"]).decode() if "keyfile_contents" in options else passphrase) != sys.argv[1]:
            invocation.return_dbus_error("org.freedesktop.UDisks2.Error.Failed", "Error unlocking /dev/sdb1: Failed to activate device: Incorrect passphrase")
            return
        new = BLOCK + "dm_2d1"
        objects[new] = {"org.freedesktop.UDisks2.Block": block("/dev/dm-1", "filesystem", "ext4", "Vault", BLOCK + "sdb1"),
                        "org.freedesktop.UDisks2.Filesystem": {"MountPoints": GLib.Variant("aay", [])}}
        objects[BLOCK + "sdb1"]["org.freedesktop.UDisks2.Encrypted"]["CleartextDevice"] = GLib.Variant("o", new)
        bus.register_object(new, IFACES["org.freedesktop.UDisks2.Filesystem"], called, None, None)
        bus.emit_signal(None, ROOT, "org.freedesktop.DBus.ObjectManager", "InterfacesAdded", GLib.Variant("(oa{sa{sv}})", (new, objects[new])))
        invocation.return_value(GLib.Variant("(o)", (new,)))
    elif method == "Mount":
        objects[where]["org.freedesktop.UDisks2.Filesystem"]["MountPoints"] = GLib.Variant("aay", [MOUNT_POINT.encode() + b"\0"])
        invocation.return_value(GLib.Variant("(s)", (MOUNT_POINT,)))


def ready(bus, name):
    bus.register_object(ROOT, IFACES["org.freedesktop.DBus.ObjectManager"], called, None, None)
    bus.register_object(ROOT + "/Manager", IFACES["org.freedesktop.UDisks2.Manager"], None, lambda *_: GLib.Variant("s", "2.10.1"), None)
    bus.register_object(BLOCK + "sdb1", IFACES["org.freedesktop.UDisks2.Encrypted"], called, None, None)


Gio.bus_own_name(Gio.BusType.SYSTEM, "org.freedesktop.UDisks2", Gio.BusNameOwnerFlags.NONE, ready, None, lambda *_: sys.exit(1))
GLib.MainLoop().run()
