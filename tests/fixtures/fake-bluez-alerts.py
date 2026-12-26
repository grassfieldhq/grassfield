#!/usr/bin/env python3
"""A phone that gives its notifications and its messages over Bluetooth by itself, for tests/integration/connect_alerts.sh (ADR-0093 lots C5
and C7): a fake bluetoothd on a private "system" bus, the phone's notification service behind it, and on a private session bus a fake
notification server and a fake obexd, with the phone's messages behind it.

  fake-bluez-alerts.py --commands FIFO

Everything a phone says goes through the private channels of AcquireNotify, 20 bytes at a time as on the smallest connection. Commands, one
a line: `pair`, `come`, `leave`, `add ID FLAGS JSON` (app, title, subtitle, message, positive, negative), `change ID FLAGS JSON`,
`remove ID`, `click NUMBER ACTION` (on this computer's notification), `reply NUMBER TEXT`, `obex` (obexd starts), `allow` (the phone's owner
allows its messages there), `text ADDRESS WORDS` (one more message, which obexd tells), `end STATUS` (of what is sent from here), `quit`.
Prints "#advertised PATH JSON", "#withdrawn", "#acquired", "#asked HEX", "#done ID positive|negative", "#shown NUMBER JSON", "#closed NUMBER",
"#found true|false", "#session TARGET", "#listed FOLDER", "#sent TO WORDS", "#left N" (files of ours that are still there), "#read HANDLE".
Refuses any bus that is not under GF_TEST_BUS_DIR. Test data only. Run it with python3 -I.
"""
import argparse
import json
import os
import socket
import struct
import sys
import time

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

SERVICE, SOURCE = "7905f431-b5ce-4e99-a40f-4b1e122d00d0", "9fbf120d-6301-42d9-8c58-25e699a21dbd"
CONTROL, DATA = "69d1d8f3-45e1-49a8-9821-9bbdfdaad9d9", "22eac6e9-24d6-4bb5-be44-b36ace7c7bfb"
ADAPTER, PHONE = "/org/bluez/hci0", "/org/bluez/hci0/dev_AA_BB_CC_DD_EE_0F"
GATT = PHONE + "/service0010"
UUIDS = {GATT + "/char0011": SOURCE, GATT + "/char0014": CONTROL, GATT + "/char0016": DATA}
OF = {uuid: path for path, uuid in UUIDS.items()}
APPS = {"net.example.Chat": "Chat", "com.apple.MobileSMS": "Messages"}
ADAPTER1 = """<node><interface name="org.bluez.Adapter1"><property name="Discoverable" type="b" access="readwrite"/></interface></node>"""
MANAGER = """<node><interface name="org.freedesktop.DBus.ObjectManager"><method name="GetManagedObjects"><arg type="a{oa{sa{sv}}}" direction="out"/></method>
<signal name="InterfacesAdded"><arg type="o"/><arg type="a{sa{sv}}"/></signal><signal name="InterfacesRemoved"><arg type="o"/><arg type="as"/></signal></interface></node>"""
ADVERTISING = """<node><interface name="org.bluez.LEAdvertisingManager1"><method name="RegisterAdvertisement"><arg type="o" direction="in"/><arg type="a{sv}" direction="in"/></method>
<method name="UnregisterAdvertisement"><arg type="o" direction="in"/></method></interface></node>"""
CHARACTERISTIC = """<node><interface name="org.bluez.GattCharacteristic1"><method name="AcquireNotify"><arg type="a{sv}" direction="in"/><arg type="h" direction="out"/><arg type="q" direction="out"/></method>
<method name="StartNotify"/><method name="WriteValue"><arg type="ay" direction="in"/><arg type="a{sv}" direction="in"/></method></interface></node>"""
NOTIFICATIONS = """<node><interface name="org.freedesktop.Notifications"><method name="Notify"><arg type="s" direction="in"/><arg type="u" direction="in"/><arg type="s" direction="in"/>
<arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="as" direction="in"/><arg type="a{sv}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="out"/></method>
<method name="CloseNotification"><arg type="u" direction="in"/></method><signal name="NotificationClosed"><arg type="u"/><arg type="u"/></signal>
<signal name="ActionInvoked"><arg type="u"/><arg type="s"/></signal><signal name="NotificationReplied"><arg type="u"/><arg type="s"/></signal></interface></node>"""
OBEX = "/org/bluez/obex"
CLIENT = """<node><interface name="org.bluez.obex.Client1"><method name="CreateSession"><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/></method>
<method name="RemoveSession"><arg type="o" direction="in"/></method></interface></node>"""
SESSION = """<node><interface name="org.bluez.obex.MessageAccess1"><method name="SetFolder"><arg type="s" direction="in"/></method><method name="ListMessages"><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="a{oa{sv}}" direction="out"/></method>
<method name="PushMessage"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/><arg type="a{sv}" direction="out"/></method></interface>
<interface name="org.bluez.obex.PhonebookAccess1"><method name="Select"><arg type="s" direction="in"/><arg type="s" direction="in"/></method>
<method name="PullAll"><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/><arg type="a{sv}" direction="out"/></method></interface></node>"""
MESSAGE = """<node><interface name="org.bluez.obex.Message1"><property name="Read" type="b" access="readwrite"/></interface></node>"""
BOOK = "BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Ama Mensah\r\nTEL;TYPE=CELL:+237 6 99 12 34 56\r\nEND:VCARD\r\n"


def say(*words):
    print(*words, flush=True)


class Bluetooth:
    def __init__(self, bus):
        self.bus, self.paired, self.connected, self.news, self.ends, self.advertised, self.found = bus, False, False, {}, {}, None, False

    def objects(self):
        text, flag = lambda v: GLib.Variant("s", v), lambda v: GLib.Variant("b", v)
        out = {ADAPTER: {"org.bluez.Adapter1": {"Address": text("00:11:22:33:44:55"), "Alias": text("bench"), "Powered": flag(True), "Discoverable": flag(self.found),
                                                "Class": GLib.Variant("u", 0x6c010c)}, "org.bluez.LEAdvertisingManager1": {}},
               PHONE: {"org.bluez.Device1": {"Address": text("AA:BB:CC:DD:EE:0F"), "Alias": text("Ewa’s phone"), "Paired": flag(self.paired), "Connected": flag(self.connected),
                                             "UUIDs": GLib.Variant("as", [SERVICE] if self.paired else [])}}}
        if self.connected:
            out[GATT] = {"org.bluez.GattService1": {"UUID": text(SERVICE), "Device": GLib.Variant("o", PHONE), "Primary": flag(True)}}
            for path, uuid in UUIDS.items():
                out[path] = {"org.bluez.GattCharacteristic1": {"UUID": text(uuid), "Service": GLib.Variant("o", GATT)}}
        return out

    def signal(self, path, interface, name, value):
        self.bus.emit_signal(None, path, interface, name, value)

    def changed(self, values):
        self.signal(PHONE, "org.freedesktop.DBus.Properties", "PropertiesChanged", GLib.Variant("(sa{sv}as)", ("org.bluez.Device1", values, [])))

    def find(self, _bus, _sender, _path, _interface, _name, value):
        self.found = value.unpack()
        say("#found", str(self.found).lower())
        return True

    def pair(self):
        self.paired = True
        self.changed({"Paired": GLib.Variant("b", True), "UUIDs": GLib.Variant("as", [SERVICE])})

    def come(self):
        self.connected = True
        self.changed({"Connected": GLib.Variant("b", True)})
        for path, interfaces in self.objects().items():
            if path.startswith(GATT):
                self.signal("/", "org.freedesktop.DBus.ObjectManager", "InterfacesAdded", GLib.Variant("(oa{sa{sv}})", (path, interfaces)))

    def leave(self):
        for path in [p for p in self.objects() if p.startswith(GATT)]:
            self.signal("/", "org.freedesktop.DBus.ObjectManager", "InterfacesRemoved", GLib.Variant("(oas)", (path, ["org.bluez.GattCharacteristic1", "org.bluez.GattService1"])))
        for end in self.ends.values():
            end.close()
        self.ends, self.connected = {}, False
        self.changed({"Connected": GLib.Variant("b", False)})

    def tell(self, kind, flags, number):
        self.ends[SOURCE].send(struct.pack("<BBBBI", kind, flags, 4, 1, number))

    def call(self, _bus, sender, path, _interface, method, parameters, invocation):
        if method == "GetManagedObjects":
            return invocation.return_value(GLib.Variant("(a{oa{sa{sv}}})", (self.objects(),)))
        if method == "UnregisterAdvertisement":
            self.advertised = None
            say("#withdrawn")
            return invocation.return_value(None)
        if method == "RegisterAdvertisement":
            name = parameters.unpack()[0]

            def read(bus, result):
                try:
                    self.advertised = bus.call_finish(result).unpack()[0]
                except GLib.Error as error:
                    return invocation.return_dbus_error("org.bluez.Error.Failed", error.message)
                say("#advertised", name, json.dumps(self.advertised, sort_keys=True))
                return invocation.return_value(None)

            return self.bus.call(sender, name, "org.freedesktop.DBus.Properties", "GetAll", GLib.Variant("(s)", ("org.bluez.LEAdvertisement1",)), None, 0, 5000, None, read)
        if method == "StartNotify":
            say("#started")  # its values would be signals that everybody reads
            return invocation.return_dbus_error("org.bluez.Error.NotPermitted", "")
        uuid = UUIDS[path]
        if method == "AcquireNotify":
            ours, theirs = socket.socketpair(socket.AF_UNIX, socket.SOCK_SEQPACKET)
            fds = Gio.UnixFDList.new()
            handle = fds.append(theirs.fileno())
            theirs.close()
            self.ends[uuid] = ours
            invocation.return_value_with_unix_fd_list(GLib.Variant("(hq)", (handle, 185)), fds)
            if uuid == SOURCE:
                say("#acquired")
                for number in self.news:  # what is there already
                    self.tell(0, self.news[number][0] | 4, number)
            return None
        return self.asked(bytes(parameters.unpack()[0]), invocation)

    def asked(self, what, invocation):
        say("#asked", what.hex())
        failed = lambda: invocation.return_dbus_error("org.bluez.Error.Failed", "Operation failed with ATT error: 0xa2")
        out = b""
        put = lambda i, value: struct.pack("<BH", i, len(value.encode())) + value.encode()
        if what[0] == 1:
            app = what[1:what.index(0, 1)].decode()
            if app not in APPS:
                return failed()
            out = b"\x01" + app.encode() + b"\0" + put(0, APPS[app])
        else:
            number = struct.unpack("<I", what[1:5])[0]
            if number not in self.news:
                return failed()
            news = self.news[number][1]
            if what[0] == 0:
                fields = [(0, "app"), (1, "title"), (2, "subtitle"), (3, "message"), (5, "date"), (6, "positive"), (7, "negative")]
                out = what[:5] + b"".join(put(i, news.get(field, "")) for i, field in fields)
            else:
                say("#done", number, "negative" if what[5] else "positive")
        for at in range(0, len(out), 20):
            self.ends[DATA].send(out[at:at + 20])
        return invocation.return_value(None)


class Notifications:
    def __init__(self, bus):
        self.bus, self.last = bus, 0

    def call(self, _bus, _sender, _path, _interface, method, parameters, invocation):
        args = parameters.unpack()
        if method == "CloseNotification":
            say("#closed", args[0])
            self.bus.emit_signal(None, "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "NotificationClosed", GLib.Variant("(uu)", (args[0], 3)))
            return invocation.return_value(None)
        app, replaces, _icon, title, body, actions, hints, _timeout = args
        if not replaces:
            self.last += 1
        number = replaces or self.last
        say("#shown", number, json.dumps({"app": app, "title": title, "body": body, "actions": actions, "from": hints.get("x-kde-origin-name"), "field": hints.get("x-kde-reply-placeholder-text")}, ensure_ascii=False, sort_keys=True))
        return invocation.return_value(GLib.Variant("(u)", (number,)))

    def click(self, number, action):
        self.bus.emit_signal(None, "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "ActionInvoked", GLib.Variant("(us)", (number, action)))


    def reply(self, number, words):
        self.bus.emit_signal(None, "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "NotificationReplied", GLib.Variant("(us)", (number, words)))


class Obex:
    """obexd, with one phone's messages: what bluez-obex 5.88 says of them, as far as grassfield-connect asks."""

    def __init__(self, bus):
        self.bus, self.allowed, self.texts, self.end, self.made, self.ours, self.folder = bus, False, [], "complete", 0, [], ""

    def start(self):
        self.bus.register_object(OBEX, Gio.DBusNodeInfo.new_for_xml(CLIENT).interfaces[0], self.call, None, None)
        Gio.bus_own_name_on_connection(self.bus, "org.bluez.obex", Gio.BusNameOwnerFlags.NONE, None, None)

    def one(self):
        self.made += 1
        return self.made

    def handle(self, number):
        return "%s/client/session%d/message%d" % (OBEX, self.map, number)

    def text(self, address, words):
        self.texts.append((address, words, time.strftime("%Y%m%dT%H%M%S")))
        number = len(self.texts)
        self.bus.register_object(self.handle(number), Gio.DBusNodeInfo.new_for_xml(MESSAGE).interfaces[0], None, lambda *_: GLib.Variant("b", False), self.read)
        self.bus.emit_signal(None, "/", "org.freedesktop.DBus.ObjectManager", "InterfacesAdded", GLib.Variant("(oa{sa{sv}})", (self.handle(number), {"org.bluez.obex.Message1": {}})))

    def read(self, _bus, _sender, path, _interface, _name, _value):
        say("#read", path.rsplit("/", 1)[1])
        return True

    def moves(self, path, invocation, status):
        transfer = "%s/transfer%d" % (path, self.one())
        invocation.return_value(GLib.Variant("(oa{sv})", (transfer, {"Status": GLib.Variant("s", "queued")})))
        self.bus.emit_signal(None, transfer, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                             GLib.Variant("(sa{sv}as)", ("org.bluez.obex.Transfer1", {"Status": GLib.Variant("s", status)}, [])))

    def call(self, _bus, _sender, path, _interface, method, parameters, invocation):
        args = parameters.unpack()
        text = lambda v: GLib.Variant("s", v)
        if method == "CreateSession":
            target = args[1]["Target"]
            say("#session", target, args[0])
            if not self.allowed:
                return invocation.return_dbus_error("org.bluez.obex.Error.Failed", "Unable to find service record")
            number = self.one()
            if target == "map":
                self.map, self.folder = number, ""
            for interface in Gio.DBusNodeInfo.new_for_xml(SESSION).interfaces:
                self.bus.register_object("%s/client/session%d" % (OBEX, number), interface, self.call, None, None)
            return invocation.return_value(GLib.Variant("(o)", ("%s/client/session%d" % (OBEX, number),)))
        if method == "SetFolder":
            self.folder = args[0]
            return invocation.return_value(None)
        # The name of a folder goes to the phone as it is: one in the folder that the session is in, never a path.
        name = {"ListMessages": 0, "PushMessage": 1}.get(method)
        if name is not None and (self.folder != "telecom/msg" or args[name] not in ("inbox", "sent", "outbox")):
            return invocation.return_dbus_error("org.bluez.obex.Error.Failed", "Not Found")
        if method == "ListMessages":
            say("#listed", args[0])
            out = {}
            if args[0] == "inbox":
                for number, (address, words, date) in enumerate(self.texts, 1):
                    out[self.handle(number)] = {"Type": text("sms-gsm"), "Subject": text(words), "Timestamp": text(date), "Sender": text(address), "SenderAddress": text(address),
                                                "Read": GLib.Variant("b", False)}
            return invocation.return_value(GLib.Variant("(a{oa{sv}})", (out,)))
        if method == "PushMessage":
            with open(args[0], encoding="utf-8", newline="") as file:
                lines = file.read().split("\r\n")
            self.ours.append(args[0])
            say("#sent", [line[4:] for line in lines if line.startswith("TEL:")][-1], " ".join(lines[lines.index("BEGIN:MSG") + 1:lines.index("END:MSG")]))
            return self.moves(path, invocation, self.end)
        if method == "PullAll":
            with open(args[0], "w", encoding="utf-8", newline="") as file:
                file.write(BOOK)
            self.ours.append(args[0])
            return self.moves(path, invocation, "complete")
        return invocation.return_value(None)

    def left(self):
        say("#left", sum(os.path.exists(path) for path in self.ours), "of", len(self.ours))


def bus_of(variable):
    address, allowed = os.environ.get(variable, ""), os.environ.get("GF_TEST_BUS_DIR", "")
    if not allowed or not address.startswith("unix:path=" + allowed + "/"):
        sys.exit("fake-bluez-alerts: refused: not a bus of the test's own")
    return Gio.DBusConnection.new_for_address_sync(address, Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--commands", required=True)
    options = args.parse_args()
    system, session, loop = bus_of("DBUS_SYSTEM_BUS_ADDRESS"), bus_of("DBUS_SESSION_BUS_ADDRESS"), GLib.MainLoop()
    bluetooth, notifications, obex = Bluetooth(system), Notifications(session), Obex(session)
    for path, xml in [("/", MANAGER), (ADAPTER, ADVERTISING)] + [(path, CHARACTERISTIC) for path in UUIDS]:
        system.register_object(path, Gio.DBusNodeInfo.new_for_xml(xml).interfaces[0], bluetooth.call, None, None)
    system.register_object(ADAPTER, Gio.DBusNodeInfo.new_for_xml(ADAPTER1).interfaces[0], None, lambda *_: GLib.Variant("b", bluetooth.found), bluetooth.find)
    session.register_object("/org/freedesktop/Notifications", Gio.DBusNodeInfo.new_for_xml(NOTIFICATIONS).interfaces[0], notifications.call, None, None)
    for bus, name in ((session, "org.freedesktop.Notifications"), (system, "org.bluez")):
        Gio.bus_own_name_on_connection(bus, name, Gio.BusNameOwnerFlags.NONE, None, lambda *_: loop.quit())

    def command(channel, _condition):
        words = channel.readline().rstrip("\n").split(" ", 3)
        if words[0] in ("pair", "come", "leave"):
            getattr(bluetooth, words[0])()
        elif words[0] in ("add", "change"):
            number, flags = int(words[1]), int(words[2])
            bluetooth.news[number] = (flags, dict({"date": time.strftime("%Y%m%dT%H%M%S")}, **json.loads(words[3])))
            if bluetooth.connected:
                bluetooth.tell(0 if words[0] == "add" else 1, flags, number)
        elif words[0] == "remove":
            bluetooth.news.pop(int(words[1]))
            if bluetooth.connected:
                bluetooth.tell(2, 0, int(words[1]))
        elif words[0] == "click":
            notifications.click(int(words[1]), words[2])
        elif words[0] == "reply":
            notifications.reply(int(words[1]), " ".join(words[2:]))
        elif words[0] == "obex":
            obex.start()
        elif words[0] == "allow":
            obex.allowed = True
        elif words[0] == "text":
            obex.text(words[1], " ".join(words[2:]))
        elif words[0] == "end":
            obex.end = words[1]
        elif words[0] == "left":
            obex.left()
        elif words[0] == "quit":
            loop.quit()
        return True

    pipe = GLib.IOChannel.unix_new(os.open(options.commands, os.O_RDWR | os.O_NONBLOCK))
    GLib.io_add_watch(pipe, GLib.PRIORITY_DEFAULT, GLib.IO_IN, command)
    loop.run()


main()
