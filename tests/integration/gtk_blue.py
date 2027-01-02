#!/usr/bin/env python3
"""No rule of GTK's own sheets keeps GTK's blue under a Grassfield theme (visual audit of January 2027, VQ-041; ADR-0035 D-8).

GTK 3's Adwaita and HighContrast and GTK 4's Default hold their accent as literal colours, in hundreds of selectors, and the theme is laid
over them: a selector more precise than the theme's wins. tests/integration/gtk_themes.sh renders a window and counts the blue; it
sees only what that window shows. This reads the sheets of the installed GTK and asks, for every selector that draws a blue, that the
theme says the same selector, as precise and later, or that a rule of the theme which wins over all of GTK's sets the same property
there. What is left to GTK is named in LEFT, with its reason.

    gtk_blue.py 3|4 THEMES_DIR        PASS or FAIL lines; SKIP (exit 0) without that GTK's introspection data
"""
import colorsys
import pathlib
import re
import sys

VERSION, THEMES = sys.argv[1], pathlib.Path(sys.argv[2])
BASE = "/org/gtk/libgtk/theme/"
# GTK's sheet -> the theme laid over it.
SHEETS = {"3": {"Adwaita/gtk-contained.css": "", "Adwaita/gtk-contained-dark.css": "-dark", "HighContrast/gtk-contained.css": "-hc",
                "HighContrast/gtk-contained-inverse.css": "-hc-dark"},
          "4": {"Default/Default-light.css": "", "Default/Default-dark.css": "-dark", "Default/Default-hc.css": "-hc",
                "Default/Default-hc-dark.css": "-hc-dark"}}[VERSION]
LEFT = (
    (r"selection-mode|touch-selection", "the blue header bar of GNOME's old selection mode, with buttons of its own on it"),
    (r"needs-attention|^(from|to|\d+%)$|keyframes", "the dot of a page that asks for attention, a gradient that moves"),
    (r"^infobar", "a link on the coloured ground of an information bar"),
    (r"^(window\.devel|\.devel)", "the mark of a development build"),
    (r"colorswatch", "a colour the user picks"),
)
# What a selector of ours says in another way: the focus ring is one rule for every control (gen-gtk-themes.py focus_css).
ELSEWHERE = {"outline-color", "outline"}


def blues(body):
    """The properties of a rule that hold a blue of GTK's accent family: its hue, whatever its shade."""
    for name, text in re.findall(r"([\w-]+)\s*:\s*([^;]*)", body):
        text = re.sub(r"rgba\(\d+, \d+, \d+, 0\)", "", text)  # transparent: where a transition starts
        for hexa, *rgb in re.findall(r"#([0-9a-f]{6})\b|rgba?\((\d+), (\d+), (\d+)", text, re.I):
            r, g, b = (int(hexa[i:i + 2], 16) for i in (0, 2, 4)) if hexa else map(int, rgb)
            hue, light, strength = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
            if 200 <= hue * 360 <= 222 and strength > 0.35 and 0.12 < light < 0.93:
                yield name


def key(selector):
    """A selector with the classes and states of each part in one order: `a:x:y` and `a:y:x` are the same one."""
    parts = re.split(r"(\s*[>+~]\s*|\s+)", selector.strip())
    return "".join(" " + p.strip() + " " if i % 2 else "".join(sorted(re.findall(r"^[\w*-]+|[.#][\w-]+|:[\w-]+(?:\([^)]*\))?", p),
                   key=lambda x: (x[0] in ".#:", x))) for i, p in enumerate(parts)).replace("  ", " ")


def rules(css):
    css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
    for selectors, body in re.findall(r"([^{};]+)\{([^{}]*)\}", css):
        for selector in selectors.split(","):
            yield selector.strip(), body


def compounds(selector):
    """A selector as its compounds, each a set of simple selectors, and the combinators between them."""
    parts = re.split(r"(\s*[>+~]\s*|\s+)", selector.strip())
    return [set(re.findall(r"^[\w*-]+|[.#][\w-]+|:[\w-]+(?:\([^)]*\))?", p)) for p in parts[::2]], [p.strip() for p in parts[1::2]]


# The mark that makes a rule of the theme win over every rule of GTK's (gen-gtk-themes.py OWN), which have no id.
OWN = ":not(#grassfield)"


def covered(selector, found, own):
    """Whether a rule marked OWN reaches every node of `selector` and sets the properties that hold its blue."""
    nodes, between = compounds(selector)
    return any(found <= names and between == joins and all(ours <= theirs for ours, theirs in zip(ruled, nodes)) for ruled, joins, names in own)


def main():
    try:
        import gi
        gi.require_version("Gtk", VERSION + ".0")
        from gi.repository import Gio, Gtk  # noqa: F401  (Gtk registers its resources)
    except (ImportError, ValueError):
        print(f"SKIP: gtk_blue: no GTK {VERSION} introspection data")
        return 0
    failed = 0
    for sheet, suffix in SHEETS.items():
        css = bytes(Gio.resources_lookup_data(BASE + sheet, 0).get_data()).decode()
        theme = list(rules((THEMES / f"Grassfield-multicolor{suffix}" / f"gtk-{VERSION}.0" / "gtk.css").read_text()))
        ours = {key(s) for s, _ in theme}
        own = [(*compounds(s.replace(OWN, "")), set(re.findall(r"([\w-]+)\s*:", body))) for s, body in theme if OWN in s]
        blue = {}
        for selector, body in rules(css):
            found = set(blues(body)) - ELSEWHERE
            if found and not any(re.search(pattern, selector) for pattern, _ in LEFT):
                blue.setdefault(key(selector), (selector, set()))[1].update(found)
        forgotten = sorted(f"{s} ({' '.join(sorted(f))})" for k, (s, f) in blue.items() if k not in ours and not covered(s, f, own))
        good = len(blue) > 100 and not forgotten
        failed += not good
        print(f"{'PASS' if good else 'FAIL'}: GTK {VERSION} {sheet}: {len(blue)} selectors draw GTK's blue, {len(forgotten)} without a "
              f"Grassfield rule{''.join(chr(10) + '  ' + f for f in forgotten)}")
    return 1 if failed else 0


sys.exit(main())
