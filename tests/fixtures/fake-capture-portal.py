#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""A pretend xdg-desktop-portal-hyprland for the pointer that leaves the screen (tests/integration/connect_input.sh): the InputCapture backend
as version 1.5.0 answers, on a session bus of its own. One zone of 1000 x 700; every call is a line of JSON on the standard output.

It refuses, as the real one does, a Release that does not say which capture it means (activation_id): this is what KDE Connect sends.

One command a line on the standard input: enter (the pointer reached the barrier) | quit
"""
import json
import socket
import sys
import threading

import gi
from gi.repository import Gio, GLib

NAME, PATH = "org.freedesktop.impl.portal.desktop.hyprland", "/org/freedesktop/portal/desktop"
CAPTURE, SESSION = "org.freedesktop.impl.portal.InputCapture", "org.freedesktop.impl.portal.Session"
XML = f"""<node><interface name="{CAPTURE}">
<method name="CreateSession"><arg type="o" direction="in"/><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="u" direction="out"/><arg type="a{{sv}}" direction="out"/></method>
<method name="GetZones"><arg type="o" direction="in"/><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="u" direction="out"/><arg type="a{{sv}}" direction="out"/></method>
<method name="SetPointerBarriers"><arg type="o" direction="in"/><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="aa{{sv}}" direction="in"/><arg type="u" direction="in"/><arg type="u" direction="out"/><arg type="a{{sv}}" direction="out"/></method>
<method name="Enable"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="u" direction="out"/><arg type="a{{sv}}" direction="out"/></method>
<method name="Disable"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="u" direction="out"/><arg type="a{{sv}}" direction="out"/></method>
<method name="Release"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="u" direction="out"/><arg type="a{{sv}}" direction="out"/></method>
<method name="ConnectToEIS"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/><arg type="h" direction="out"/></method>
<signal name="Activated"><arg type="o"/><arg type="a{{sv}}"/></signal>
<signal name="Deactivated"><arg type="o"/><arg type="a{{sv}}"/></signal>
<property name="SupportedCapabilities" type="u" access="read"/><property name="version" type="u" access="read"/>
</interface><interface name="{SESSION}"><method name="Close"/><signal name="Closed"/><property name="version" type="u" access="read"/></interface></node>"""
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
capture, session = Gio.DBusNodeInfo.new_for_xml(XML).interfaces
state = {"session": "", "number": 0, "held": False, "sockets": []}


def say(**what):
    print(json.dumps(what), flush=True)


def call(_bus, _sender, path, interface, method, args, invocation):
    given = args.unpack()
    if interface == SESSION:
        say(call="Close", session=path)
        invocation.return_value(None)
        return
    if method == "CreateSession":
        state["session"] = given[1]
        bus.register_object(given[1], session, call, get, None)
        say(call=method)
        invocation.return_value(GLib.Variant("(ua{sv})", (0, {"capabilities": GLib.Variant("u", 3)})))
    elif method == "GetZones":
        invocation.return_value(GLib.Variant("(ua{sv})", (0, {"zones": GLib.Variant("a(uuii)", [(1000, 700, 0, 0)]), "zone_set": GLib.Variant("u", 1)})))
    elif method == "SetPointerBarriers":
        say(call=method, barrier=list(given[4][0]["position"]))
        invocation.return_value(GLib.Variant("(ua{sv})", (0, {"failed_barriers": GLib.Variant("au", [])})))
    elif method == "ConnectToEIS":
        ours, theirs = socket.socketpair()
        state["sockets"] += [ours, theirs]
        fds = Gio.UnixFDList.new()
        invocation.return_value_with_unix_fd_list(GLib.Variant("(h)", (fds.append(theirs.fileno()),)), fds)
    elif method == "Release":
        named = given[2].get("activation_id")
        good = state["held"] and named == state["number"]
        say(call=method, activation_id=named, position=given[2].get("cursor_position"), released=good)
        state["held"] = state["held"] and not good
        invocation.return_value(GLib.Variant("(ua{sv})", (0 if good else 2, {})))
    else:
        say(call=method)
        invocation.return_value(GLib.Variant("(ua{sv})", (0, {})))


def get(_bus, _sender, _path, interface, name):
    return GLib.Variant("u", 3 if name == "SupportedCapabilities" else 1)


def order(word):
    if word == "enter":
        state["number"] += 1
        state["held"] = True
        bus.emit_signal(None, PATH, CAPTURE, "Activated", GLib.Variant("(oa{sv})", (state["session"], {
            "activation_id": GLib.Variant("u", state["number"]), "barrier_id": GLib.Variant("u", 1), "cursor_position": GLib.Variant("(dd)", (1000.0, 350.0))})))
        say(call="Activated", activation_id=state["number"])
    elif word == "quit":
        loop.quit()


def listen():
    for line in sys.stdin:
        GLib.idle_add(order, line.strip())
    GLib.idle_add(loop.quit)


loop = GLib.MainLoop()
bus.register_object(PATH, capture, call, get, None)
Gio.bus_own_name_on_connection(bus, NAME, 0, lambda *_: say(call="ready"), None)
threading.Thread(target=listen, daemon=True).start()
loop.run()
