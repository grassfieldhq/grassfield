#!/usr/bin/env python3
"""One of each control whose shape the Grassfield themes draw, alone on the window's ground, for tests/integration/gtk_controls.sh: a
switch on and off, a check box on and off, a radio button on, a slider, a progress bar and a scroll bar, then, in GTK 4, a header bar with
a button and the title buttons. Beside them the widgets whose colours are the same in the three toolkits: a button, one that destroys, a
field, a list with its selected row, two tabs, a choice of two and a choice of two in a header bar. In a third column
what they meet in applications: buttons deep in a header bar, buttons on a selected row, a stepper at its limit, a line between two panes, a
softer label, what lies over a picture, a header bar in selection mode. Their texts are full blocks, whose colour a screenshot shows whole.
It prints where each one is (`AT name x y width height`, in the window), then READY, then `SWITCHED on|off` each time the first switch
changes, and quits after argv[2] seconds.

    gtk-controls.py 3|4|adw SECONDS        (GTK 4: GF_SPECIMEN_THEME, GF_SPECIMEN_DARK=1, GF_SPECIMEN_CONTRAST=1; libadwaita:
                                            GF_SPECIMEN_DARK=1, and its own ADW_DEBUG_HIGH_CONTRAST=1)
"""
import os
import sys

import gi

TOOLKIT, SECONDS = sys.argv[1], float(sys.argv[2])
FOUR = TOOLKIT != "3"
BLOCK = "\u2588\u2588"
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


def classed(widget, *names):
    for name in names:
        widget.get_style_context().add_class(name)
    return widget


def meetings():
    """(name, widget, the part whose place is said): the widgets where two rules meet."""
    def block(*classes):
        button = classed(Gtk.Button(label=BLOCK), *classes)
        return button

    def line(*widgets, spacing=12):
        box = Gtk.Box(spacing=spacing)
        for widget in widgets:
            pack(box, widget)
        return box

    bar, deep, loss, first, member = Gtk.HeaderBar(), block("suggested-action"), block("destructive-action"), block(), block("suggested-action")
    bar.pack_start(line(deep, loss))
    bar.pack_start(classed(line(first, member, spacing=0), "linked"))
    yield "bar-deep", bar, lambda: deep
    yield "bar-deep-loss", None, lambda: loss
    yield "bar-member", None, lambda: member
    rows, on_row = Gtk.ListBox(), [block(), block("destructive-action"), block("suggested-action")]
    rows.append(line(*on_row)) if FOUR else rows.add(line(*on_row))
    rows.select_row(rows.get_row_at_index(0))
    yield "row-button", rows, lambda: on_row[0]
    yield "row-loss", None, lambda: on_row[1]
    yield "row-main", None, lambda: on_row[2]

    def stepper(spin):
        """The + of a spin button."""
        if FOUR:
            return spin.get_last_child()
        found = []
        spin.forall(found.append)
        return found[-1] if found else spin

    full, over = Gtk.SpinButton.new_with_range(0, 10, 1), Gtk.SpinButton.new_with_range(0, 10, 1)
    full.set_value(10)
    over.set_value(5)
    yield "spin-full", full, lambda: full
    panes = Gtk.Paned(orientation=Gtk.Orientation.VERTICAL)
    for add in ("set_start_child", "set_end_child") if FOUR else ("add1", "add2"):
        page = Gtk.Box()
        page.set_size_request(200, 16)
        getattr(panes, add)(page)
    yield "panes", panes, lambda: panes
    rule = Gtk.Separator()
    rule.set_size_request(200, -1)
    yield "line", rule, lambda: rule
    dim = classed(Gtk.Label(label=BLOCK), "dim-label")
    dim.set_halign(Gtk.Align.START)
    yield "dim", dim, lambda: dim
    # Over a picture, in a window that is not active (the state is given: the test has one window)
    shown, behind, pressed = block(), block(), Gtk.ToggleButton(label=BLOCK)
    pressed.set_active(True)
    behind.set_state_flags(Gtk.StateFlags.BACKDROP, False)
    pressed.set_state_flags(Gtk.StateFlags.PRELIGHT, False)
    yield "over-button", classed(line(shown, behind, pressed, over), "osd"), lambda: shown
    yield "over-behind", None, lambda: behind
    yield "over-pressed", None, lambda: pressed
    yield "over-spin", None, lambda: over
    if not FOUR:
        bar = classed(Gtk.HeaderBar(), "selection-mode")
        bar.set_title(BLOCK)
        bar.set_subtitle(BLOCK)
        names = {}

        def find(widget):
            if isinstance(widget, Gtk.Label):
                names["subtitle" if widget.get_style_context().has_class("subtitle") else "title"] = widget
            if isinstance(widget, Gtk.Container):
                widget.forall(find)

        def label(name):
            find(bar)
            return names[name]
        yield "choosing-title", bar, lambda: label("title")
        yield "choosing-subtitle", None, lambda: label("subtitle")


window = Gtk.Window()
window.set_title("gtk-controls")
window.set_default_size(1100, 560)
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
    first_bar = bar
both, parts = Gtk.Box(spacing=16), []
pack(both, column)
for widgets in (surfaces, meetings):
    beside = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
    for side in ("top", "bottom", "end"):
        getattr(beside, f"set_margin_{side}")(24)
    beside.set_size_request(280, -1)
    for name, widget, part in widgets():
        if widget is not None:
            pack(beside, widget)
        if name:
            parts.append((name, part))
    pack(both, beside)
placed[0][1].connect("notify::active", lambda switch, _: print("SWITCHED", "on" if switch.get_active() else "off", flush=True))
window.set_child(both) if FOUR else window.add(both)


def capsule():
    """The title buttons of the first header bar, which has them once its window is shown."""
    nodes = [first_bar]
    for node in nodes:
        child = node.get_first_child()
        while child:
            nodes.append(child)
            child = child.get_next_sibling()
    return [("capsule", node) for node in nodes if node.get_css_name() == "windowcontrols" and not node.has_css_class("empty")][:1]


def say_where():
    for name, widget in placed + (capsule() if FOUR else []) + [(name, part()) for name, part in parts]:
        if FOUR:
            _, r = widget.compute_bounds(window)
            at = r.get_x(), r.get_y(), r.get_width(), r.get_height()
        else:
            r = widget.get_allocation()
            at = *widget.translate_coordinates(window, 0, 0), r.width, r.height
        print("AT", name, *(round(v) for v in at), flush=True)
    print("READY", flush=True)
    return False


window.present() if FOUR else window.show_all()
GLib.timeout_add(500, say_where)
loop = GLib.MainLoop()
GLib.timeout_add(int(SECONDS * 1000), loop.quit)
loop.run()
