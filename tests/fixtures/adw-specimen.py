#!/usr/bin/env python3
"""A libadwaita window with the places the libadwaita sheet (ui/tools/gen-gtk-themes.py libadwaita_css, owner decision Q-26)
colours and rounds: a header bar with the window controls, a boxed list (a card) with a switch on, a check box and an entry
with selected text, a suggested and a plain button, a progress bar and a link. It prints READY once drawn and quits after
argv[1] seconds (0: stays).

    adw-specimen.py SECONDS
"""
import sys

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, GLib, Gtk  # noqa: E402

SECONDS = float(sys.argv[1])
TITLE = "adw-specimen"


def build():
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
    for side in ("top", "bottom", "start", "end"):
        getattr(box, f"set_margin_{side}")(18)
    rows = Gtk.ListBox()
    rows.add_css_class("boxed-list")
    rows.set_selection_mode(Gtk.SelectionMode.NONE)
    switch_row = Adw.SwitchRow(title="A switch that is on")
    switch_row.set_active(True)
    rows.append(switch_row)
    check_row = Adw.ActionRow(title="A check box")
    check = Gtk.CheckButton()
    check.set_active(True)
    check_row.add_prefix(check)
    rows.append(check_row)
    entry_row = Adw.EntryRow(title="A field")
    entry_row.set_text("Selected text in a field")
    rows.append(entry_row)
    box.append(rows)
    buttons = Gtk.Box(spacing=12)
    suggested = Gtk.Button(label="Default action")
    suggested.add_css_class("suggested-action")
    buttons.append(suggested)
    buttons.append(Gtk.Button(label="Other action"))
    pill = Gtk.Button(label="Accent")
    pill.add_css_class("pill")
    pill.add_css_class("suggested-action")
    buttons.append(pill)
    box.append(buttons)
    progress = Gtk.ProgressBar()
    progress.set_fraction(0.6)
    box.append(progress)
    box.append(Gtk.LinkButton(uri="https://example.invalid/", label="A link"))
    accent = Gtk.Label(label="Accent text on the window")
    accent.add_css_class("accent")
    box.append(accent)
    return box, entry_row


def main():
    app = Adw.Application(application_id="org.grassfield.AdwSpecimen")

    def activate(application):
        window = Adw.ApplicationWindow(application=application, title=TITLE)
        window.set_default_size(560, 520)
        view = Adw.ToolbarView()
        view.add_top_bar(Adw.HeaderBar())
        content, entry_row = build()
        view.set_content(content)
        window.set_content(view)
        window.present()

        def ready():
            entry_row.grab_focus()
            entry_row.select_region(0, 8)
            print("READY", flush=True)
            return False

        GLib.timeout_add(300, ready)
        if SECONDS > 0:
            GLib.timeout_add(int(SECONDS * 1000), application.quit)

    app.connect("activate", activate)
    app.run([])


main()
