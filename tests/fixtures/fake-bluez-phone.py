#!/usr/bin/env python3
"""A phone that takes calls, for tests/integration/connect_calls.sh (ADR-0093 lot C3): a fake bluetoothd on a private "system" bus with one
adapter and one connected phone, and the phone's end of the Hands-Free Profile (HFP 1.8, the audio gateway), so that the installed
PipeWire makes a real gateway of it.

  fake-bluez-phone.py --commands FIFO

PipeWire registers its hands-free profile; the phone connects to it with a socket pair and answers its AT commands. There is no radio: the
call's sound (SCO) cannot come. Commands, one a line: `ring NUMBER` (waiting when a call is on), `answered` (on the phone itself), `end`
(every call), `leave` (the phone disconnects), `quit`. Prints "#connected", then each AT command it receives ("AT ...").
Refuses any bus that is not under GF_TEST_BUS_DIR. Test data only. Run it with python3 -I.
"""
import argparse
import os
import socket
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

HF_UUID, AG_UUID = "0000111e-0000-1000-8000-00805f9b34fb", "0000111f-0000-1000-8000-00805f9b34fb"
ADAPTER, PHONE = "/org/bluez/hci0", "/org/bluez/hci0/dev_AA_BB_CC_DD_EE_0F"
XML = {
    "org.freedesktop.DBus.ObjectManager": """<method name="GetManagedObjects"><arg type="a{oa{sa{sv}}}" direction="out"/></method>
<signal name="InterfacesAdded"><arg type="o"/><arg type="a{sa{sv}}"/></signal><signal name="InterfacesRemoved"><arg type="o"/><arg type="as"/></signal>""",
    "org.bluez.ProfileManager1": """<method name="RegisterProfile"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/></method>
<method name="UnregisterProfile"><arg type="o" direction="in"/></method>""",
    "org.bluez.Adapter1": "", "org.bluez.Device1": """<method name="Connect"/><method name="Disconnect"/><method name="ConnectProfile"><arg type="s" direction="in"/></method>""",
}
ACTIVE, HELD, INCOMING, WAITING = 0, 1, 4, 5


def variants(values):
    return {k: GLib.Variant(t, v) for k, (t, v) in values.items()}


OBJECTS = {
    "/org/bluez": {"org.bluez.ProfileManager1": {}},  # PipeWire registers its profiles once it sees it here
    ADAPTER: {"org.bluez.Adapter1": variants({"Address": ("s", "00:11:22:33:44:55"), "Name": ("s", "bench"), "Alias": ("s", "bench"), "Class": ("u", 0x6C010C),
                                              "Powered": ("b", True), "UUIDs": ("as", []), "Modalias": ("s", "usb:v1D6Bp0246d0557")})},
    PHONE: {"org.bluez.Device1": variants({"Address": ("s", "AA:BB:CC:DD:EE:0F"), "Name": ("s", "Pixel 9"), "Alias": ("s", "Pixel 9"), "Class": ("u", 0x5A020C),
                                           "Icon": ("s", "phone"), "Paired": ("b", True), "Trusted": ("b", True), "Blocked": ("b", False), "Connected": ("b", True),
                                           "UUIDs": ("as", [AG_UUID]), "Adapter": ("o", ADAPTER), "ServicesResolved": ("b", True)})},
}


class Phone:
    """The audio gateway: its calls [state, number], and the line to the computer."""

    def __init__(self):
        self.line, self.calls, self.buffer = None, [], b""

    def connect(self, bus, sender, path):
        ours, theirs = socket.socketpair(socket.AF_UNIX, socket.SOCK_STREAM)
        fds = Gio.UnixFDList.new()
        handle = fds.append(theirs.fileno())
        self.line = ours
        GLib.io_add_watch(ours.fileno(), GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, self.heard)
        bus.call_with_unix_fd_list(sender, path, "org.bluez.Profile1", "NewConnection", GLib.Variant("(oha{sv})", (PHONE, handle, {})), None, Gio.DBusCallFlags.NONE, 5000, fds, None,
                                   lambda *_: theirs.close())
        print("#connected", flush=True)

    def say(self, *lines):
        if self.line:
            self.line.sendall("".join("\r\n%s\r\n" % line for line in lines).encode())

    def indicators(self):
        """call, callsetup, callheld"""
        states = [c[0] for c in self.calls]
        return (int(ACTIVE in states or HELD in states), int(INCOMING in states or WAITING in states), 1 if HELD in states and ACTIVE in states else 2 if HELD in states else 0)

    def move(self, change):
        before = self.indicators()
        change()
        self.say(*["+CIEV: %d,%d" % (i + 2, now) for i, (was, now) in enumerate(zip(before, self.indicators())) if was != now])

    def ring(self, number):
        waits = bool(self.calls)
        self.move(lambda: self.calls.append([WAITING if waits else INCOMING, number]))
        self.say('+CCWA: "%s",145' % number) if waits else self.say("RING", '+CLIP: "%s",145' % number)

    def set(self, *changes):
        def apply():
            for state, becomes in changes:
                for call in [c for c in self.calls if c[0] == state]:
                    if becomes is None:
                        self.calls.remove(call)
                    else:
                        call[0] = becomes + 100  # not taken twice
            for call in self.calls:
                call[0] %= 100
        self.move(apply)

    def heard(self, _fd, condition):
        data = self.line.recv(4096) if condition & GLib.IO_IN else b""
        if not data:
            self.line = None
            return False
        self.buffer += data
        while b"\r" in self.buffer:
            command, self.buffer = self.buffer.split(b"\r", 1)
            self.answer(command.decode(errors="replace").strip())
        return True

    def answer(self, command):
        print(command, flush=True)
        if command.startswith("AT+BRSF="):
            self.say("+BRSF: 353")  # three-way calls, reject, call status and extended errors; no codec negotiation
        elif command == "AT+CIND=?":
            self.say('+CIND: ("service",(0,1)),("call",(0,1)),("callsetup",(0-3)),("callheld",(0-2)),("signal",(0-5)),("roam",(0,1)),("battchg",(0-5))')
        elif command == "AT+CIND?":
            self.say("+CIND: 1,%d,%d,%d,4,0,3" % self.indicators())
        elif command == "AT+CHLD=?":
            self.say("+CHLD: (0,1,2,3)")
        elif command == "AT+CLCC":
            self.say(*['+CLCC: %d,1,%d,0,0,"%s",145' % (i + 1, state, number) for i, (state, number) in enumerate(self.calls)])
        self.say("OK")
        if command == "ATA":
            self.set((INCOMING, ACTIVE))
        elif command == "AT+CHUP":
            self.set((INCOMING, None)) if self.calls and self.calls[0][0] == INCOMING else self.set((ACTIVE, None))
        elif command == "AT+CHLD=0":
            self.set((WAITING, None)) if any(c[0] == WAITING for c in self.calls) else self.set((HELD, None))
        elif command == "AT+CHLD=1":
            self.set((ACTIVE, None), (WAITING if any(c[0] == WAITING for c in self.calls) else HELD, ACTIVE))
        elif command == "AT+CHLD=2":
            self.set((ACTIVE, HELD), (WAITING, ACTIVE)) if any(c[0] == WAITING for c in self.calls) else self.set((ACTIVE, HELD), (HELD, ACTIVE))


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--commands", required=True)
    options = args.parse_args()
    address, allowed = os.environ.get("DBUS_SYSTEM_BUS_ADDRESS", ""), os.environ.get("GF_TEST_BUS_DIR", "")
    if not allowed or not address.startswith("unix:path=" + allowed + "/"):
        sys.exit("fake-bluez-phone: refused: not a bus of the test's own")
    bus = Gio.DBusConnection.new_for_address_sync(address, Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)
    phone, loop = Phone(), GLib.MainLoop()

    def call(_bus, sender, _path, _interface, method, parameters, invocation):
        if method == "GetManagedObjects":
            return invocation.return_value(GLib.Variant("(a{oa{sa{sv}}})", (OBJECTS,)))
        if method == "RegisterProfile" and parameters.unpack()[1] == HF_UUID:
            GLib.timeout_add(300, lambda: phone.connect(bus, sender, parameters.unpack()[0]))
        invocation.return_value(None)

    def get(_bus, _sender, path, interface, name):
        return OBJECTS[path][interface][name]

    for path, interface in (("/", "org.freedesktop.DBus.ObjectManager"), ("/org/bluez", "org.bluez.ProfileManager1"), (ADAPTER, "org.bluez.Adapter1"), (PHONE, "org.bluez.Device1")):
        properties = "".join('<property name="%s" type="%s" access="read"/>' % (k, v.get_type_string()) for k, v in OBJECTS.get(path, {}).get(interface, {}).items())
        node = Gio.DBusNodeInfo.new_for_xml('<node><interface name="%s">%s%s</interface></node>' % (interface, XML[interface], properties))
        bus.register_object(path, node.interfaces[0], call, get, None)
    Gio.bus_own_name_on_connection(bus, "org.bluez", Gio.BusNameOwnerFlags.NONE, None, lambda *_: loop.quit())

    def command(channel, _condition):
        words = channel.readline().split()
        if not words:
            return True
        if words[0] == "ring":
            phone.ring(words[1])
        elif words[0] == "answered":
            phone.set((INCOMING, ACTIVE))
        elif words[0] == "end":
            phone.move(phone.calls.clear)
        elif words[0] == "leave" and phone.line:
            phone.line.shutdown(socket.SHUT_RDWR)
        elif words[0] == "quit":
            loop.quit()
        return True

    pipe = GLib.IOChannel.unix_new(os.open(options.commands, os.O_RDWR | os.O_NONBLOCK))
    GLib.io_add_watch(pipe, GLib.PRIORITY_DEFAULT, GLib.IO_IN, command)
    loop.run()


main()
