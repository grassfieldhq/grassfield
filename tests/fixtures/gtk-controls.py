#!/usr/bin/env python3
"""One of each control whose shape the Grassfield themes draw, alone on the window's ground, for tests/integration/gtk_controls.sh: a
switch on and off, a check box on and off, a radio button on, a slider, a progress bar and a scroll bar, then, in GTK 4, a header bar with
a button and the title buttons. Beside them the widgets whose colours are the same in the three toolkits: a button, one that destroys, a
field, a list with its selected row, two tabs, a choice of two and a choice of two in a header bar. It prints where each one is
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


def pack(box, widget):
    box.append(widget) if FOUR else box.pack_start(widget, False, False, 0)


def surfaces():
    """(name, widget, the part whose place is said), top to bottom."""
    for name, style in (("button", None), ("button-loss", "destructive-action")):
        button = Gtk.Button(label="A button")
        if style:
            button.get_style_context().add_class(style)
        yield name, button, lambda widget=button: widget
    field = Gtk.Entry()
    yield "field", field, lambda: field
    rows = Gtk.ListBox()
    for text in ("One", "Two"):
        rows.append(Gtk.Label(label=text)) if FOUR else rows.add(Gtk.Label(label=text))
    rows.select_row(rows.get_row_at_index(0))
    yield "row", rows, lambda: rows.get_row_at_index(0)
    book = Gtk.Notebook()
    labels = Gtk.Label(label="First"), Gtk.Label(label="Second")
    for label in labels:
        book.append_page(Gtk.Label(label="A page"), label)
    yield "tab-current", book, lambda: labels[0]
    yield "tab-other", None, lambda: labels[1]
    stack = Gtk.Stack()
    for name in ("Left", "Right"):
        stack.add_titled(Gtk.Label(label=name), name, name)
    switchers = Gtk.StackSwitcher(), Gtk.StackSwitcher()
    for switcher in switchers:
        switcher.set_stack(stack)

    def button_of(switcher, index):
        return [*switcher][index] if FOUR else switcher.get_children()[index]

    yield "segment-chosen", switchers[0], lambda: button_of(switchers[0], 0)
    yield "segment-other", None, lambda: button_of(switchers[0], 1)
    yield None, stack, None
    bar = Gtk.HeaderBar()
    bar.pack_start(switchers[1])
    yield "bar-chosen", bar, lambda: button_of(switchers[1], 0)
    yield "bar-other", None, lambda: button_of(switchers[1], 1)


window = Gtk.Window()
window.set_title("gtk-controls")
window.set_default_size(620, 520)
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
beside, parts = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16), []
for side in ("top", "bottom", "end"):
    getattr(beside, f"set_margin_{side}")(24)
beside.set_size_request(280, -1)
for name, widget, part in surfaces():
    if widget is not None:
        pack(beside, widget)
    if name:
        parts.append((name, part))
both = Gtk.Box(spacing=16)
pack(both, column)
pack(both, beside)
placed[0][1].connect("notify::active", lambda switch, _: print("SWITCHED", "on" if switch.get_active() else "off", flush=True))
window.set_child(both) if FOUR else window.add(both)


def say_where():
    for name, widget in placed + [(name, part()) for name, part in parts]:
        if FOUR:
            _, r = widget.compute_bounds(window)
            at = r.get_x(), r.get_y(), r.get_width(), r.get_height()
        else:
            r = widget.get_allocation()
            x, y = widget.get_parent().translate_coordinates(window, 0, 0) if widget.get_parent().get_has_window() else (0, 0)
            at = r.x + x, r.y + y, r.width, r.height
        print("AT", name, *(round(v) for v in at), flush=True)
    print("READY", flush=True)
    return False


window.present() if FOUR else window.show_all()
GLib.timeout_add(500, say_where)
loop = GLib.MainLoop()
GLib.timeout_add(int(SECONDS * 1000), loop.quit)
loop.run()
