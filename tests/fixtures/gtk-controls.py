#!/usr/bin/env python3
"""One of each control whose shape the Grassfield themes draw, alone on the window's ground, for tests/integration/gtk_controls.sh: a
switch on and off, a check box on and off, a radio button on, a slider, a progress bar and a scroll bar, then, in GTK 4, a header bar with
a button and the title buttons. It prints where each one is
(`AT name x y width height`, in the window), then READY, then `SWITCHED on|off` each time the first switch changes, and quits after
argv[2] seconds.

    gtk-controls.py 3|4|adw SECONDS        (GTK 4: GF_SPECIMEN_THEME, GF_SPECIMEN_DARK=1, GF_SPECIMEN_CONTRAST=1; libadwaita:
                                            GF_SPECIMEN_DARK=1, and its own ADW_DEBUG_HIGH_CONTRAST=1)
"""
import os
import sys

import gi

TOOLKIT, SECONDS = sys.argv[1], float(sys.argv[2])
FOUR = TOOLKIT != "3"
gi.require_version("Gtk", "4.0" if FOUR else "3.0")
from gi.repository import GLib, Gtk  # noqa: E402

DARK = os.environ.get("GF_SPECIMEN_DARK") == "1"
if TOOLKIT == "adw":
    gi.require_version("Adw", "1")
    from gi.repository import Adw
    Adw.init()
    Adw.StyleManager.get_default().set_color_scheme(Adw.ColorScheme.FORCE_DARK if DARK else Adw.ColorScheme.FORCE_LIGHT)


def controls():
    """(name, widget), top to bottom."""
    for name, on in (("switch-on", True), ("switch-off", False)):
        widget = Gtk.Switch()
        widget.set_active(on)
        yield name, widget
    for name, on in (("check-on", True), ("check-off", False)):
        widget = Gtk.CheckButton()
        widget.set_active(on)
        yield name, widget
    other = Gtk.CheckButton() if FOUR else Gtk.RadioButton()
    radio = Gtk.CheckButton() if FOUR else Gtk.RadioButton.new_from_widget(other)
    if FOUR:
        radio.set_group(other)
    radio.set_active(True)
    yield "radio-on", radio
    slider = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
    slider.set_draw_value(False)
    slider.set_value(50)
    slider.set_size_request(200, -1)
    yield "slider", slider
    bar = Gtk.ProgressBar()
    bar.set_fraction(0.5)
    bar.set_size_request(200, -1)
    yield "progress", bar
    yield "scroll", Gtk.Scrollbar(orientation=Gtk.Orientation.VERTICAL, adjustment=Gtk.Adjustment(value=0, lower=0, upper=100, page_size=10))


window = Gtk.Window()
window.set_title("gtk-controls")
window.set_default_size(300, 520)
if TOOLKIT == "4":
    settings = Gtk.Settings.get_default()
    settings.set_property("gtk-interface-color-scheme", Gtk.InterfaceColorScheme.DARK if DARK else Gtk.InterfaceColorScheme.LIGHT)
    if os.environ.get("GF_SPECIMEN_CONTRAST") == "1":
        settings.set_property("gtk-interface-contrast", Gtk.InterfaceContrast.MORE)
    settings.set_property("gtk-theme-name", os.environ["GF_SPECIMEN_THEME"])
column = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
for side in ("top", "bottom", "start", "end"):
    getattr(column, f"set_margin_{side}")(24)
placed = []
for name, widget in controls():
    widget.set_halign(Gtk.Align.START)
    if name == "scroll":
        widget.set_size_request(-1, 120)
    column.append(widget) if FOUR else column.pack_start(widget, False, False, 0)
    placed.append((name, widget))
if FOUR:
    bar, in_bar = Gtk.HeaderBar(), Gtk.Button(label="A button")
    bar.pack_start(in_bar)
    column.append(bar)
    placed.append(("bar-button", in_bar))
    nodes = [bar]
    for node in nodes:
        child = node.get_first_child()
        while child:
            nodes.append(child)
            child = child.get_next_sibling()
    placed += [("capsule", node) for node in nodes if node.get_css_name() == "windowcontrols" and not node.has_css_class("empty")][:1]
placed[0][1].connect("notify::active", lambda switch, _: print("SWITCHED", "on" if switch.get_active() else "off", flush=True))
window.set_child(column) if FOUR else window.add(column)


def say_where():
    for name, widget in placed:
        if FOUR:
            _, r = widget.compute_bounds(window)
            at = r.get_x(), r.get_y(), r.get_width(), r.get_height()
        else:
            r = widget.get_allocation()
            at = r.x, r.y, r.width, r.height
        print("AT", name, *(round(v) for v in at), flush=True)
    print("READY", flush=True)
    return False


window.present() if FOUR else window.show_all()
GLib.timeout_add(500, say_where)
loop = GLib.MainLoop()
GLib.timeout_add(int(SECONDS * 1000), loop.quit)
loop.run()
