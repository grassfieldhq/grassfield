#!/usr/bin/env python3
"""Generate the Grassfield GTK themes and the libadwaita sheet from ui/tokens/tokens.json (stdlib only; ADR-0035 D-8, owner
decisions Q7 and Q-26).

36 themes: Grassfield-<accent>[-hc][-dark], one per accent of ui/Grassfield/Ui/Accent.js, appearance (-dark) and Increase
Contrast (-hc). Each is CSS only: GTK's own built-in stylesheet (GTK 3's Adwaita, or HighContrast with -hc; GTK 4's Default,
or Default-hc; imported from the GTK library's resources, never copied) followed by Grassfield's rules for the places where
that stylesheet draws its accent: selected rows and text, checked boxes, radios and switches, suggested buttons, progress
bars, sliders and level bars, focused fields, selected tabs, menu items under the pointer, and links; then the vegetal grounds,
the widgets drawn from the tokens (fields, buttons, tabs, menus and popovers, header bars; not in -hc), the shapes of the
controls (controls_css: switch, check box, radio button, slider, progress and level bars, scroll bar, tooltip, as the apps'
components of the same names draw them, with their stronger edges in -hc), the keyboard focus
ring (R-8.3) and the title buttons of client-side header bars, drawn as the capsule of the compositor plugin and the apps
(cahier des charges R-4.1; GTK 3 header bars and GTK 4 window controls).

Variants. GTK 4 picks a file of the theme by the interface's colour scheme and contrast (GTK 4.24: gtk.css, gtk-dark.css,
gtk-hc.css, gtk-hc-dark.css) and falls back to its own Default stylesheet when the file is missing; GTK 3 loads gtk-dark.css
for an app that prefers the dark variant. Every theme ships each of them: gtk.css is the theme's own (its name says the
appearance and contrast), and each variant file imports the gtk.css of the theme of the same accent whose name says what the
variant asks (GTK 3 keeps the theme's contrast). A dark theme's gtk-hc.css stays dark: GTK 4.20 to 4.22, which Flatpak's runtimes
keep for years, ask for it in the dark appearance too (ADR-0130).

The libadwaita sheet (owner decision Q-26). libadwaita apps read no GTK theme; GTK 4 lays the user's
$XDG_CONFIG_HOME/gtk-4.0/gtk.css over them (and over every other GTK 4 app). Grassfield-<accent>/gtk-4.0/libadwaita.css, one
per accent, holds libadwaita's named colours (accent, window, view, header bar, cards, popovers, dialogs, sidebars) for both
appearances (`@media (prefers-color-scheme: dark)`), the radii by role, the shapes of the controls and of the other widgets, the focus
ring and the capsule. A GTK 4 theme hands it its own colours, which it takes first (theme_gives). The session links the
user's file to it (packaging/bin/grassfield-portal-config, apps/portal-settings); never through GTK_THEME.

The Settings portal backend names the theme of the current appearance, accent and contrast in org.gnome.desktop.interface
gtk-theme (apps/portal-settings/src/portalvalues.h); GTK 3 apps read it with GTK_USE_PORTAL=1, GTK 4 apps with
GDK_DEBUG=portals. Increase Contrast keeps the colours below (the shell's contrastBoost does not change the accent either):
the widgets have an edge, stronger separators and the ink for their softer text (surface_colours), and the shapes of the controls take
the tokens' Increase Contrast values.

Colours (the same rules as the shell, Accent.js):
  accent      thin marks without text (sliders, progress): the appearance's accent
  selection   fills that carry text or a mark (selected rows, checked boxes, switches, suggested buttons): the light accent and
              its text colour in the light appearance; color.selectionDark in the dark one (selectionPair); a window that is
              not active selects in color.<appearance>.inactiveSelection with the text colour (R-4.1.8)
  highlight   selected text in fields, labels and editors, and the menu row under the pointer (docs/design-system.md section
              12.6): the appearance's accent and its text colour (highlight, "automatic"; the `accent.highlight` setting is not
              followed: a theme per highlight would make 162 themes)
  focus       the accent where it holds control.focusRingMinContrast against the window, else the text colour (focusRing),
              control.focusOutline wide, control.focusGap off the shape, opaque (control.focusOutlineOpacity)
  link        one blue in every accent (accentLight.blue / accentDark.blue), so that a link never reads as a selection
  grounds     the vegetal grounds (cahier des charges R-5.5.2), in the -hc themes too (Increase Contrast keeps the grounds as
              the Grassfield apps do): the window ground, views and lists are the appearance's
              windowBackground, cards, boxed lists, menus and popovers its groupFill (owner decision Q-48), header bars the
              plugin's own title bar colour (titlebar.background*), text its text colour
  widgets     fields fieldFill (light; the text colour at the control fill opacity in dark, as the shared TextField), buttons
              the control fill (Button.qml), radii radius.control, menus radius.menu with rows at radius.highlight, popovers
              radius.popover, tabs, header bars, sidebars and messages as the apps' (docs/design-system.md sections 6.1, 12.6 to 12.9)
Borders, pressed and hovered fills are the shell's overlays made opaque here (material.borderOpacity, material.hoverOpacity,
control.pressedOpacity over the appearance's materialBorder and hover colours), so the CSS needs no colour function of either GTK
version. Visited links stay blue.

The capsule's symbols are drawn from the shared symbol geometry (window.capsuleGlyph*, the same drawing as the apps' WindowGlyph
and the plugin's glyphMask), in the colour of each state: SVG files under gtk-3.0/assets (GTK 3 reads no data: URL), PNG data:
URLs in GTK 4 and in the libadwaita sheet (data_url: an SVG there delays every GTK 4 application); a 1x and a 2x drawing
(-gtk-scaled), each on its own device grid. GTK takes the 2x one at every scale over 1. Its own symbolic icons in the buttons are
hidden. The marks of the check boxes (the apps' checkmark and minus, read from branding/icons/symbolic, and the radio button's dot) are
made the same way.

The window symbols of the icon theme (UI audit of 2026-12-09, section 9, lot G): window-close-symbolic,
window-minimize-symbolic, window-maximize-symbolic and window-restore-symbolic, the same three drawings as filled outlines
(GTK recolours a symbolic icon by its fill), for what draws the title buttons from the icon theme rather than from the theme's
CSS (browsers, GTK's own close buttons on tabs, bars and dialogs): written to branding/icons/theme/scalable/actions, the first
layer of the session's icon theme (packaging/arch/icons-compose.py), so no other theme's chevrons or coloured dots answer to
those names.

Usage: gen-gtk-themes.py OUTDIR         write OUTDIR/Grassfield-*/{index.theme,gtk-3.0/...,gtk-4.0/...}
       gen-gtk-themes.py --list         print the theme names
       gen-gtk-themes.py --icons DIR    write the window symbols DIR/window-*-symbolic.svg
       gen-gtk-themes.py --source-styles DIR  write the GtkSourceView 5 styles DIR/grassfield[-dark].xml
"""
import base64
import functools
import json
import math
import pathlib
import re
import struct
import sys
import zlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
TOKENS = ROOT / "ui" / "tokens" / "tokens.json"

# (dark, increase contrast) -> GTK's stylesheet
GTK3_IMPORT = {(False, False): "resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained.css",
               (True, False): "resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained-dark.css",
               (False, True): "resource:///org/gtk/libgtk/theme/HighContrast/gtk-contained.css",
               (True, True): "resource:///org/gtk/libgtk/theme/HighContrast/gtk-contained-inverse.css"}
GTK4_IMPORT = {(False, False): "resource:///org/gtk/libgtk/theme/Default/Default-light.css",
               (True, False): "resource:///org/gtk/libgtk/theme/Default/Default-dark.css",
               (False, True): "resource:///org/gtk/libgtk/theme/Default/Default-hc.css",
               (True, True): "resource:///org/gtk/libgtk/theme/Default/Default-hc-dark.css"}
# The variant files GTK looks for, and the (dark, increase contrast) each one asks for (None: the theme's own).
GTK4_VARIANTS = {"gtk-dark.css": (True, False), "gtk-hc.css": (False, True), "gtk-hc-dark.css": (True, True)}
GTK3_VARIANTS = {"gtk-dark.css": (True, None)}

SYMBOLS = ("close", "minimize", "maximize")  # GTK's title button classes; maximize draws the zoom square (R-4.1.3)
TEXT_CONTRAST = 4.5  # gate A2 (CLAUDE.md section 6): text 4.5:1
STATES = ("rest", "backdrop", "hover")


def load():
    return json.loads(TOKENS.read_text())


def value(leaf):
    return leaf["value"] if isinstance(leaf, dict) else leaf


def accent_names(tokens):
    light = tokens["color"]["accentLight"]
    return ["multicolor"] + [n for n in light if not n.endswith("Text")]


def rgb(hex_colour):
    h = hex_colour.lstrip("#")[-6:]
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]


def luminance(hex_colour):
    def f(v):
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (f(c) for c in rgb(hex_colour))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = luminance(a), luminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def mix(hex_colour, over, amount):
    """`over` laid on `hex_colour` at `amount` (0..1), as #RRGGBB: the shell's overlays (hover, pressed, border) made opaque."""
    return "#%02X%02X%02X" % tuple(round((a * (1 - amount) + b * amount) * 255) for a, b in zip(rgb(hex_colour), rgb(over)))


def with_alpha(hex_colour, alpha):
    r, g, b = (round(c * 255) for c in rgb(hex_colour))
    return f"rgba({r}, {g}, {b}, {alpha})"


def laid(ground, *colours):
    """The opaque colour that CSS colours (surface_colours) make, one over the other, on a ground."""
    for colour in colours:
        if colour.startswith("rgba"):
            r, g, b, a = (float(n) for n in re.findall(r"[\d.]+", colour))
            ground = mix(ground, f"#{int(r):02X}{int(g):02X}{int(b):02X}", a)
        elif colour != "transparent":
            ground = colour
    return ground


def num(x):
    """A number as CSS and SVG write it: at most four decimals, no trailing zeros."""
    text = f"{x:.4f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def capsule(tokens, dark, ink, accent, accent_text):
    """The capsule of the compositor plugin's title bar and of the apps (cahier des charges R-4.1; window.* tokens,
    compositor/src/core/TitlebarLayout.cpp capsuleLook), for the title buttons of GTK client-side header bars: monochrome at rest
    (the ink at window.capsuleFillOpacity* inside, at window.capsuleOutlineOpacity round it), the outline only and dimmed
    symbols while the window is not active (backdrop), the accent under the pointer, the button under the pointer filled
    (Terre with a white symbol for close, the accent with its text colour for the others), the pressed disc darkened by
    window.capsulePressedShade, and the sizes in whole pixels."""
    w = tokens["window"]
    close = value(w["closeColor"])
    shade = value(w["capsulePressedShade"])
    out = {"capsuleFill": with_alpha(ink, value(w["capsuleFillOpacityDark" if dark else "capsuleFillOpacityLight"])),
           "capsuleEdge": with_alpha(ink, value(w["capsuleOutlineOpacity"])),
           "capsuleHoverFill": with_alpha(accent, value(w["capsuleHoverTintOpacity"])),
           "capsuleHoverEdge": with_alpha(accent, value(w["capsuleHoverOutlineOpacity"])),
           "capsulePressedFill": with_alpha(accent, value(w["capsulePressedOpacity"])),
           "capsuleInk": ink, "capsuleInkInactive": with_alpha(ink, value(w["capsuleInactiveGlyphOpacity"])),
           "capsuleInactiveOpacity": value(w["capsuleInactiveGlyphOpacity"]),
           "capsuleClose": close, "capsuleCloseInk": value(w["capsuleCloseGlyph"]),
           "capsuleClosePressed": mix(close, "#000000", shade),
           "capsuleAccent": accent, "capsuleAccentInk": accent_text, "capsuleAccentPressed": mix(accent, "#000000", shade)}
    out.update({"capsuleHeight": value(w["capsuleHeight"]), "capsuleButton": value(w["capsuleButtonSize"]),
                "capsulePadding": value(w["capsulePadding"]), "capsuleGap": value(w["capsuleGap"]),
                "capsuleRadius": value(w["capsuleRadius"]), "capsuleGlyph": value(w["capsuleGlyphSize"]),
                "capsuleInset": value(w["capsuleInsetTitlebar"])})
    return out


def widgets(tokens, dark, ground, view, hc=False):
    """The widgets drawn from the tokens (docs/design-system.md sections 6.1, 12.6 to 12.8; the shared TextField, Button and
    MenuItem of Grassfield.Ui), as opaque colours over the window ground. Increase Contrast (`hc`) has a stronger edge and the text colour
    for what is secondary."""
    color, material, control, radius = tokens["color"], tokens["material"], tokens["control"], tokens["radius"]
    appearance = color["dark" if dark else "light"]
    text, fill = value(appearance["text"]), value(appearance["fill"])
    border, overlay = value(appearance["materialBorder"]), value(appearance["hover"])
    fill_opacity = value(material["fillOpacity" if dark else "fillOpacityLight"])
    button = mix(ground, fill, fill_opacity)
    field = mix(ground, fill, fill_opacity) if dark else value(appearance["fieldFill"])
    edge = material["borderOpacity"]["increaseContrast"] if hc else value(material["borderOpacity"])
    return {"fieldBg": field, "fieldText": text if dark else value(appearance["fieldText"]),
            # A field's border: in the light appearance, and with Increase Contrast (FieldFrame.qml).
            "fieldBorder": "transparent" if dark and not hc else mix(field, border, edge),
            "placeholder": value(appearance["textSecondary" if hc else "fieldPlaceholder"]),
            "statusOff": value(appearance["statusOff"]), "statusWarn": value(appearance["statusWarn"]),
            "buttonBg": button,
            "buttonHover": mix(button, overlay, value(material["hoverOpacity"])),
            "buttonActive": mix(button, overlay, value(control["pressedOpacity"])),
            "separator": mix(ground, value(appearance["separator"]),
                             value(material["separatorOpacity" if dark else "separatorOpacityLight"])),
            "textSecondary": value(appearance["windowTextSecondary"]),
            "inactiveSelection": value(appearance["inactiveSelection"]),
            "radiusControl": value(radius["control"]), "radiusMenu": value(radius["menu"]),
            "radiusHighlight": value(radius["highlight"]), "radiusPopover": value(radius["popover"]),
            "radiusGroup": value(radius["group"]), "radiusWindow": value(radius["sheet"]), "radiusAlert": value(radius["alert"]),
            "menuPadding": value(tokens["menu"]["padding"]), "menuRow": value(tokens["menu"]["itemHeight"]),
            "controlHeight": value(control["buttonHeight"])}


def palette(tokens, name, dark, hc=False):
    """The colours of one theme, every one from the tokens."""
    color = tokens["color"]
    appearance = color["dark" if dark else "light"]
    if name == "multicolor":
        accent, accent_text = value(appearance["accent"]), value(appearance["accentText"])
        light_accent, light_text = value(color["light"]["accent"]), value(color["light"]["accentText"])
    else:
        group = color["accentDark" if dark else "accentLight"]
        accent, accent_text = value(group[name]), value(group[name + "Text"])
        light_accent, light_text = value(color["accentLight"][name]), value(color["accentLight"][name + "Text"])
    if dark:
        selection, selection_text = value(color["selectionDark"][name]), value(color["selectionDark"][name + "Text"])
    else:
        selection, selection_text = light_accent, light_text
    window = value(appearance["windowBackground"])
    text = value(appearance["text"])
    minimum = value(tokens["control"]["focusRingMinContrast"])
    focus = accent if contrast(accent, window) >= minimum else text
    # The accent as text (libadwaita's accent_color: links of its own, .accent labels) and the horizon line (progress bars, sliders,
    # level bars, the selected tab: docs/design-system.md section 12.22, Q-53) as Accent.js apply() gives them to the shell: a light
    # accent has a darker shade for them (color.accentInkLight), the default accent a line of its own (accentLine). Text falls back to
    # the text colour where that shade is under A2's 4.5:1 on the window and view grounds.
    ground_card = value(appearance["groupFill"])
    shade = accent if dark or name not in color["accentInkLight"] else value(color["accentInkLight"][name])
    accent_ink = shade if min(contrast(shade, window), contrast(shade, ground_card)) >= TEXT_CONTRAST else text
    accent_line = value(appearance["accentLine"]) if name == "multicolor" else shade
    link = value(color["accentDark" if dark else "accentLight"]["blue"])
    # A warning and a success: the fills of the orange and green accents with their text; as text, the accent's ink where it holds A2's
    # 4.5:1 on the grounds, else the text colour.
    fills = color["selectionDark" if dark else "accentLight"]

    def readable(name):
        found = value(color["accentDark"][name]) if dark else value(color["accentInkLight"].get(name, color["accentLight"][name]))
        return found if min(contrast(found, window), contrast(found, ground_card)) >= TEXT_CONTRAST else text

    status = {"destructive": value(appearance["destructive"]), "destructiveText": value(appearance["destructiveText"]), "danger": value(appearance["danger"]),
              "warnFill": value(fills["orange"]), "warnFillText": value(fills["orangeText"]), "warnInk": readable("orange"),
              "doneFill": value(fills["green"]), "doneFillText": value(fills["greenText"]), "doneInk": readable("green")}
    # The shell's overlays: hover and pressed lay the appearance's hover colour on a fill, a border its material border colour.
    overlay, border = value(appearance["hover"]), value(appearance["materialBorder"])
    # Owner decision Q-48 (UI audit of 2026-12-12, C4): a third-party window has the Grassfield apps' ground, windowBackground,
    # its views and lists too (Files' list is on it); cards, boxed lists and popovers are raised on groupFill, as Settings' groups.
    grounds = {"groundWindow": window, "groundView": window, "groundCard": ground_card, "ink": text,
               "groundTitlebar": value(tokens["titlebar"]["backgroundDark" if dark else "backgroundLight"]),
               "groundSidebar": value(appearance["sidebarFill"])}
    return {**grounds, **status, **capsule(tokens, dark, text, accent, accent_text), **widgets(tokens, dark, grounds["groundWindow"], window, hc),
            "dark": dark, "accent": accent, "accentText": accent_text, "accentInk": accent_ink, "accentLine": accent_line,
            "selection": selection, "selectionText": selection_text,
            "highlight": accent, "highlightText": accent_text, "focus": focus,
            "focusRing": with_alpha(focus, value(tokens["control"]["focusOutlineOpacity"])), "link": link,
            "focusWidth": value(tokens["control"]["focusOutline"]), "focusGap": value(tokens["control"]["focusGap"]),
            "selectionHover": mix(selection, overlay, value(tokens["material"]["hoverOpacity"])),
            "selectionActive": mix(selection, overlay, value(tokens["control"]["pressedOpacity"])),
            "selectionDisabled": mix(selection, selection_text, value(tokens["material"]["disabledOpacity"])),
            "band": with_alpha(accent, value(tokens["files"]["rubberBandOpacity"])),
            "knob": value(appearance["knob"]),
            "window": window, "text": text}


def theme_name(name, dark, hc=False):
    return f"Grassfield-{name}" + ("-hc" if hc else "") + ("-dark" if dark else "")


def header(name, dark, hc, gtk):
    return (f"/* GENERATED by ui/tools/gen-gtk-themes.py from ui/tokens/tokens.json (ADR-0035 D-8). Do not edit.\n"
            f"   {theme_name(name, dark, hc)} for GTK {gtk}: GTK's built-in stylesheet, then the Grassfield {name} accent and its\n"
            f"   selection colours where that stylesheet draws its own accent. */\n")


# --- the capsule's symbols ------------------------------------------------------------------------------------------------------

def symbol_shape(tokens, kind, scale=1):
    """The geometry of one capsule symbol (cahier des charges R-4.1.3, R-4.1.7; docs/design-system.md section 12.3), the drawing of
    WindowGlyph.qml: in a window.capsuleGlyphSize box the cross spans window.capsuleCloseSpan, the bar window.capsuleMinimizeSpan,
    the square's centre line window.capsuleZoomSpan with a window.capsuleZoomRadius corner, all centred, one
    window.capsuleGlyphStroke with round caps. A stroke along a row or a column of pixels (the bar, the square's sides) sits on
    the device grid of `scale`: a pixel's centre for an odd width in device pixels, a pixel edge for an even one.
    (box, stroke, lines [(x1, y1, x2, y2)], square (low, side, radius) or None)."""
    w = tokens["window"]
    box, stroke = value(w["capsuleGlyphSize"]), value(w["capsuleGlyphStroke"])
    mid = box / 2
    device = max(1, round(stroke * scale))

    def on_grid(v):
        d = v * scale
        return ((math.floor(d) + 0.5) if device % 2 == 1 else round(d)) / scale

    if kind == "close":
        h = value(w["capsuleCloseSpan"]) / 2
        return box, stroke, [(mid - h, mid - h, mid + h, mid + h), (mid - h, mid + h, mid + h, mid - h)], None
    if kind == "minimize":
        h = value(w["capsuleMinimizeSpan"]) / 2
        return box, stroke, [(mid - h, on_grid(mid), mid + h, on_grid(mid))], None
    low = on_grid(mid - value(w["capsuleZoomSpan"]) / 2)
    return box, stroke, [], (low, box - 2 * low, value(w["capsuleZoomRadius"]))


def symbol_svg(tokens, kind, colour, alpha=1.0, scale=1):
    """One capsule symbol (symbol_shape) as SVG: GTK 3's files."""
    box, stroke, lines, square = symbol_shape(tokens, kind, scale)
    if square:
        low, side, radius = square
        shape = (f"<rect x='{num(low)}' y='{num(low)}' width='{num(side)}' height='{num(side)}' "
                 f"rx='{num(radius)}' stroke-linejoin='round'/>")
    else:
        d = "".join(f"M{num(x1)} {num(y1)}" + (f"H{num(x2)}" if y1 == y2 else f"L{num(x2)} {num(y2)}") for x1, y1, x2, y2 in lines)
        shape = f"<path d='{d}' stroke-linecap='round'/>"
    opacity = f" stroke-opacity='{num(alpha)}'" if alpha < 1 else ""
    return (f"<svg xmlns='http://www.w3.org/2000/svg' width='{num(box * scale)}' height='{num(box * scale)}' "
            f"viewBox='0 0 {num(box)} {num(box)}'><g fill='none' stroke='{colour}' stroke-width='{num(stroke)}'{opacity}>"
            f"{shape}</g></svg>")


# Samples along each side of a device pixel: 256 levels of coverage, what a PNG's alpha holds.
PNG_SAMPLES = 16


@functools.cache
def coverage(box, stroke, lines, square, scale):
    """How much of each device pixel a symbol covers, 0 to 1, row by row: the distance to its centre line, half a stroke wide."""
    side, half = round(box * scale), stroke / 2

    def inside(x, y):
        for x1, y1, x2, y2 in lines:
            dx, dy = x2 - x1, y2 - y1
            t = max(0.0, min(1.0, ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)))
            if math.hypot(x - x1 - t * dx, y - y1 - t * dy) <= half:
                return True
        if square:
            low, length, radius = square
            qx, qy = (abs(v - low - length / 2) - length / 2 + radius for v in (x, y))
            return abs(math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - radius) <= half
        return False

    steps = [(i + 0.5) / PNG_SAMPLES for i in range(PNG_SAMPLES)]
    return [[sum(inside((col + u) / scale, (row + v) / scale) for v in steps for u in steps) / PNG_SAMPLES ** 2
             for col in range(side)] for row in range(side)]


def symbol_png(tokens, kind, colour, alpha=1.0, scale=1):
    """One capsule symbol (symbol_shape) as a PNG of `scale` device pixels per pixel, its colour in every pixel and its shape in the
    alpha: GTK 4's images."""
    box, stroke, lines, square = symbol_shape(tokens, kind, scale)
    return png_image(coverage(box, stroke, tuple(lines), square, scale), colour, alpha)


def png_image(rows, colour, alpha=1.0):
    """A PNG of `colour` whose alpha is the coverage of each device pixel (0 to 1, row by row)."""
    ink = bytes.fromhex(colour.lstrip("#")[:6])
    # Eight bits of red, green, blue and alpha, no filter; nothing under an empty pixel.
    raw = b"".join(b"\0" + b"".join(ink + bytes([level]) if level else b"\0\0\0\0" for level in (round(255 * c * alpha) for c in row)) for row in rows)

    def chunk(name, data):
        return struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))

    size = len(rows)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


# A symbolic icon's nominal size, and the size GTK asks of a title button's icon (GTK_ICON_SIZE_MENU, 16 px); the capsule's
# symbol sits centred in it at its own size (window.capsuleGlyphSize), as in the capsule.
ICON_SIZE = 16
# The icon names of the title buttons, and the capsule symbol each one draws (restore: the same zoom square, R-4.1.3).
WINDOW_ICONS = {"window-close-symbolic": "close", "window-minimize-symbolic": "minimize",
                "window-maximize-symbolic": "maximize", "window-restore-symbolic": "maximize"}


def rounded_rect(x, y, w, h, r):
    """A closed rounded rectangle as SVG path data (r clamped to half the shorter side)."""
    r = max(0.0, min(r, w / 2, h / 2))
    if r == 0:
        return f"M{num(x)} {num(y)}H{num(x + w)}V{num(y + h)}H{num(x)}Z"
    arc = f"A{num(r)} {num(r)} 0 0 1 "
    return (f"M{num(x + r)} {num(y)}H{num(x + w - r)}{arc}{num(x + w)} {num(y + r)}V{num(y + h - r)}{arc}{num(x + w - r)} {num(y + h)}"
            f"H{num(x + r)}{arc}{num(x)} {num(y + h - r)}V{num(y + r)}{arc}{num(x + r)} {num(y)}Z")


def symbolic_icon_svg(tokens, kind):
    """One capsule symbol as a symbolic icon: the drawing of symbol_svg (1x device grid) as filled outlines of its stroke
    (round caps and corners kept), centred in an ICON_SIZE box, in the light appearance's text colour (GTK and KDE recolour
    it to the text of its context)."""
    w = tokens["window"]
    box, stroke = value(w["capsuleGlyphSize"]), value(w["capsuleGlyphStroke"])
    off = (ICON_SIZE - box) / 2
    mid = off + box / 2
    half = stroke / 2

    def on_grid(v):  # symbol_svg's grid at scale 1, in the icon's coordinates
        device = max(1, round(stroke))
        return (math.floor(v) + 0.5) if device % 2 == 1 else round(v)

    if kind == "close":
        h = value(w["capsuleCloseSpan"]) / 2
        length = 2 * h * math.sqrt(2) + stroke
        bar = rounded_rect(mid - length / 2, mid - half, length, stroke, half)
        shape = "".join(f"<path transform='rotate({angle} {num(mid)} {num(mid)})' d='{bar}'/>" for angle in (45, -45))
    elif kind == "minimize":
        h = value(w["capsuleMinimizeSpan"]) / 2
        y = on_grid(mid)
        shape = f"<path d='{rounded_rect(mid - h - half, y - half, 2 * h + stroke, stroke, half)}'/>"
    else:
        low = on_grid(mid - value(w["capsuleZoomSpan"]) / 2)
        side = 2 * mid - 2 * low
        r = value(w["capsuleZoomRadius"])
        outer = rounded_rect(low - half, low - half, side + stroke, side + stroke, r + half)
        inner = rounded_rect(low + half, low + half, side - stroke, side - stroke, r - half)
        shape = f"<path fill-rule='evenodd' d='{outer}{inner}'/>"
    ink = value(tokens["color"]["light"]["text"])
    return (f"<svg xmlns='http://www.w3.org/2000/svg' width='{ICON_SIZE}' height='{ICON_SIZE}' viewBox='0 0 {ICON_SIZE} {ICON_SIZE}'>"
            f"<g fill='{ink}'>{shape}</g></svg>\n")


def window_icons(tokens):
    """{file name: SVG text} of the icon theme's window symbols."""
    return {f"{name}.svg": symbolic_icon_svg(tokens, kind) for name, kind in WINDOW_ICONS.items()}


def symbol_colour(p, kind, state):
    """(colour, alpha) of a symbol in a state: the ink at rest, dimmed in the backdrop, white on Terre or the accent's text
    colour on the accent under the pointer."""
    if state == "rest":
        return p["capsuleInk"], 1.0
    if state == "backdrop":
        return p["capsuleInk"], p["capsuleInactiveOpacity"]
    return (p["capsuleCloseInk"] if kind == "close" else p["capsuleAccentInk"]), 1.0


def asset_name(kind, state, scale):
    return f"assets/{kind}-{state}" + ("@2" if scale == 2 else "") + ".svg"


def gtk3_assets(tokens, p):
    """GTK 3's symbol files: {relative path under gtk-3.0: SVG text}."""
    out = {}
    for kind in SYMBOLS:
        for state in STATES:
            colour, alpha = symbol_colour(p, kind, state)
            for scale in (1, 2):
                out[asset_name(kind, state, scale)] = symbol_svg(tokens, kind, colour, alpha, scale)
    for name in MARKS:
        for scale in (1, 2):
            for off, alpha in (("", 1.0), ("-off", value(tokens["material"]["disabledOpacity"]))):
                out[f"assets/{name}{off}" + ("@2" if scale == 2 else "") + ".svg"] = mark_svg(tokens, name, p["selectionText"], alpha, scale)
            for role, colour in MARK_ROLES.items():
                out[f"assets/{name}-{role}" + ("@2" if scale == 2 else "") + ".svg"] = mark_svg(tokens, name, p[colour], 1.0, scale)
    return out


def data_url(png):
    """PNG, which GTK 4 decodes itself: it hands an SVG to a sandboxed process of its own, one after the other, for each image of a
    sheet and before the application's first window (72 of them: 13 s on a slow computer; the audit of 2026-12-24, A2a-12)."""
    return "data:image/png;base64," + base64.b64encode(png).decode("ascii")


def symbol_image(version, tokens, p, kind, state):
    """The CSS image of a symbol: GTK 3 the theme's files, GTK 4 data: URLs; 1x and 2x."""
    if version == 3:
        return f'-gtk-scaled(url("{asset_name(kind, state, 1)}"), url("{asset_name(kind, state, 2)}"))'
    colour, alpha = symbol_colour(p, kind, state)
    one, two = (data_url(symbol_png(tokens, kind, colour, alpha, s)) for s in (1, 2))
    return f'-gtk-scaled(url("{one}"), url("{two}"))'


# --- the marks of a check box -----------------------------------------------------------------------------------------------------

# Checked and neither: the symbols the apps' CheckBox draws (Grassfield Glyphs, branding/glyphs; this file only reads them). Chosen:
# the dot of RadioButton.
MARKS = ("checkmark", "minus", "dot")
MARK_GRID = 24  # the symbols' own box
CURVE_STEPS = 8  # straight pieces of one curve: at 2x, under a hundredth of a device pixel from it


@functools.cache
def symbol_outline(name):
    """The outline of a symbol, as path data on its MARK_GRID box."""
    found = re.findall(r' d="([^"]+)"', (ROOT / "branding" / "icons" / "symbolic" / "16" / f"{name}.svg").read_text())
    if len(found) != 1:
        raise ValueError(f"{name}.svg holds {len(found)} outlines, one expected")
    return found[0]


def outline(path):
    """The polygons of path data made of absolute M, L, C and Z, what the symbols are written in."""
    shapes, here = [], None
    for command, text in re.findall(r"([A-Za-z])([^A-Za-z]*)", path):
        v = [float(n) for n in re.findall(r"-?\d+(?:\.\d+)?", text)]
        if command == "M":
            shapes.append([tuple(v[:2])])
        elif command == "L":
            shapes[-1] += [tuple(v[i:i + 2]) for i in range(0, len(v), 2)]
        elif command == "C":
            for i in range(0, len(v), 6):
                x1, y1, x2, y2, x3, y3 = v[i:i + 6]
                for step in range(1, CURVE_STEPS + 1):
                    t, u = step / CURVE_STEPS, 1 - step / CURVE_STEPS
                    shapes[-1].append(tuple(u ** 3 * a + 3 * u * u * t * b + 3 * u * t * t * c + t ** 3 * d
                                            for a, b, c, d in zip(here, (x1, y1), (x2, y2), (x3, y3))))
                here = shapes[-1][-1]
        elif command != "Z":
            raise ValueError(f"path command {command}")
        here = shapes[-1][-1]
    return shapes


def mark_box(tokens):
    """(box, offset, scale) of a mark: the inside of a check box's border, the mark control.checkMarkInset off the check box's side."""
    control = tokens["control"]
    size, line = value(control["checkBoxSize"]), value(control["borderWidth"])
    inset = value(control["checkMarkInset"])
    return size - 2 * line, inset - line, (size - 2 * inset) / MARK_GRID


def mark_path(tokens, name):
    """The outline of a mark, as path data on the MARK_GRID box: a symbol's own, or the dot's disc."""
    if name != "dot":
        return symbol_outline(name)
    mid, r = MARK_GRID / 2, check_dot(value(tokens["control"]["checkBoxSize"])) / 2 / mark_box(tokens)[2]
    near, far = mid - r, mid + r
    low, high = mid - r * ARC, mid + r * ARC
    points = ((high, near, far, low, far, mid), (far, high, high, far, mid, far), (low, far, near, high, near, mid), (near, low, low, near, mid, near))
    return f"M{num(mid)} {num(near)}" + "".join("C" + " ".join(num(round(n, 3)) for n in curve) for curve in points) + "Z"


# A quarter of a circle as one cubic curve: how far its control points are along the tangents, in radii.
ARC = 4 / 3 * math.tan(math.pi / 8)


def check_dot(box):
    """A radio button's dot (RadioButton.qml): a third of the disc, with the disc's parity so that it centres on the grid."""
    dot = round(box / 3)
    return dot + (box - dot) % 2


@functools.cache
def mark_coverage(path, box, offset, factor, scale):
    """How much of each device pixel a symbol's outline covers, 0 to 1, row by row (the non-zero rule of SVG)."""
    side = round(box * scale)
    edges = [(ax, ay, bx, by) for shape in outline(path) for (ax, ay), (bx, by) in zip(shape, shape[1:] + shape[:1]) if ay != by]
    edges = [tuple((n * factor + offset) * scale for n in edge) for edge in edges]
    rows = [[0.0] * side for _ in range(side)]
    for row in range(side):
        for sample in range(PNG_SAMPLES):
            y = row + (sample + 0.5) / PNG_SAMPLES
            crossings = sorted((ax + (y - ay) * (bx - ax) / (by - ay), 1 if by > ay else -1)
                               for ax, ay, bx, by in edges if min(ay, by) <= y < max(ay, by))
            winding = 0
            for (x, way), (after, _) in zip(crossings, crossings[1:]):
                winding += way
                if winding:
                    for col in range(max(0, math.floor(x)), min(side, math.ceil(after))):
                        rows[row][col] += max(0.0, min(after, col + 1) - max(x, col)) / PNG_SAMPLES
    return [[min(1.0, c) for c in row] for row in rows]


def mark_png(tokens, name, colour, scale=1):
    """A check box's mark as a PNG, for GTK 4 (data_url)."""
    return png_image(mark_coverage(mark_path(tokens, name), *mark_box(tokens), scale), colour)


def mark_svg(tokens, name, colour, alpha=1.0, scale=1):
    """A check box's mark as SVG: GTK 3's files."""
    box, offset, factor = mark_box(tokens)
    opacity = f" fill-opacity='{num(alpha)}'" if alpha < 1 else ""
    return (f"<svg xmlns='http://www.w3.org/2000/svg' width='{num(box * scale)}' height='{num(box * scale)}' viewBox='0 0 {num(box)} {num(box)}'>"
            f"<path transform='translate({num(offset)} {num(offset)}) scale({num(factor)})' fill='{colour}'{opacity} d='{mark_path(tokens, name)}'/></svg>")


# A mark that is not on the selection's fill: in a window that is not active and in a menu, in the text colour; in a menu's highlighted
# row, in that row's.
MARK_ROLES = {"ink": "ink", "menu": "highlightText"}


def mark_image(version, tokens, name, colour):
    """The CSS image of a mark, 1x and 2x: GTK 3 the theme's files, GTK 4 data: URLs."""
    if version == 3:
        return f'-gtk-scaled(url("assets/{name}.svg"), url("assets/{name}@2.svg"))'
    one, two = (data_url(mark_png(tokens, name, colour, scale)) for scale in (1, 2))
    return f'-gtk-scaled(url("{one}"), url("{two}"))'


BUTTONS = SYMBOLS
# GTK's own metrics under the capsule (GTK 3.24.52 Adwaita, GTK 4.24.2 Default): the header bar's side padding (6 px; 4 px in a
# default decoration, the frame GTK 3 draws for a window without a header bar), the header bar's content height (46 px), which
# the box of the title buttons fills (the capsule keeps its own height by the margins above and below it), GTK 3's spacing
# between the title buttons (the header bar's own `spacing`, 6 px: CSS cannot set it, a negative margin brings the gap back to
# the capsule's), and the default decoration's height (its buttons' height plus 4 px above and below: no margin needed).
GTK_BAR_PADDING = 6
GTK_DECORATION_PADDING = 4
GTK_BAR_HEIGHT = 46
GTK3_BUTTON_SPACING = 6
# The height of a button, which is the height a switch is given in a tool bar; and what GTK 3 keeps round a tooltip's text by itself (no CSS reaches it).
GTK_BUTTON_HEIGHT = 34
GTK3_TOOLTIP_MARGIN = 6
# A GTK 4 theme draws the edge of a field by itself (sheet_hints_css), libadwaita has none to give.
FIELD_LINE = "var(--grassfield-field-line, 1px)"
# An icon in a header bar's button: what a button there holds at least.
GTK_BAR_ICON = 16
# What wears the keyboard's focus ring in GTK 4 (R-8.3): the focused widget itself. `:focus-visible` alone also matches every widget
# around it (a ring round a whole question, a line across a window). The text of a field is a node inside it, so the field wears the
# ring; a text one writes in (a text view) has none, its caret is the cue and a ring round a whole page would cross the window.
FOCUSED = ("*:focus:focus-visible:not(text):not(textview), entry:focus-within, spinbutton:not(.vertical):focus-within, "
           "spinbutton.vertical > text:focus-within")


def capsule_css(version, hc, p, tokens):
    """The title buttons as the capsule (cahier des charges R-4.1.1 to R-4.1.3, R-4.1.7; window.* tokens): the box that holds them
    is the capsule (window.capsuleHeight high, radius window.capsuleRadius, window.capsulePadding inside, window.capsuleGap
    between the buttons), the buttons are window.capsuleButtonSize circles carrying the capsule's own symbols (symbol_svg),
    always shown; GTK's icons are hidden. A window that is not active (backdrop) keeps the outline and dims the symbols. Under
    the pointer the button fills: close in Terre with a white symbol, minimize and maximize in the accent with its text colour;
    pressed, the disc darkens by window.capsulePressedShade. GTK 4 also tints the whole capsule while the pointer is over it
    (GTK 3 never sets :hover on the box that holds the buttons, measured: each button keeps its own state). Increase Contrast
    doubles the outline in the ink. The capsule sits window.capsuleInsetTitlebar from the side.
    Specificity: every button rule names its button (.close, .minimize, .maximize) and GTK 4's `.image-button` (and the header bar
    in GTK 4), so it outranks GTK's `button.titlebutton:not(.appmenu)` (0,2,1), `.default-decoration.titlebar:not(headerbar)
    button.titlebutton` (0,3,2), Default's `button.image-button` (0,1,1), `windowcontrols button:hover > image` (0,1,3) and
    `headerbar windowcontrols.end > button:last-child` (0,2,3)."""
    h, b, pad, gap, radius, glyph, inset = (p["capsuleHeight"], p["capsuleButton"], p["capsulePadding"], p["capsuleGap"],
                                            p["capsuleRadius"], p["capsuleGlyph"], p["capsuleInset"])
    edge = f"inset 0 0 0 {2 if hc else 1}px {p['capsuleInk'] if hc else p['capsuleEdge']}"
    hover_edge = f"inset 0 0 0 {2 if hc else 1}px {p['capsuleInk'] if hc else p['capsuleHoverEdge']}"
    margin = (GTK_BAR_HEIGHT - h) // 2
    image = lambda kind, state: symbol_image(version, tokens, p, kind, state)  # noqa: E731
    out = "\n/* Capsule (window.* tokens, as the compositor plugin's title bar and the apps draw it; cahier des charges R-4.1) */\n"
    if version == 3:
        pre = ("headerbar", ".default-decoration.titlebar")
        box = ", ".join(f"{x} box.{side}" for x in pre for side in ("left", "right"))
        box_bd = ", ".join(f"{x} box.{side}:backdrop" for x in pre for side in ("left", "right"))
        sel = lambda k, state="": ", ".join(f"{x} button.titlebutton.{k}{state}" for x in pre)  # noqa: E731
        img = lambda k, state="": ", ".join(f"{x} button.titlebutton.{k}{state} image" for x in pre)  # noqa: E731
        # The bar puts GTK3_BUTTON_SPACING between two buttons; each gives up its half, and the box takes back what the first and the
        # last gave. On every button and not between two, because Chrome reads one button's margins alone (audit of 2026-12-24, A3-38).
        # Once the application puts a widget at that side of its bar, GTK shows a line (separator.titlebutton) in the box, after the buttons
        # at the left and before them at the right, with GTK3_BUTTON_SPACING of its own: the line is not drawn, and the button next to it
        # takes its room back, so that the capsule ends where its last button does. At the left only maximize can: nothing tells
        # another button that the line, and not a button, follows it (a dialog's lone close keeps those 6 px).
        pull_left = (GTK3_BUTTON_SPACING - gap + 1) // 2
        pull_right = GTK3_BUTTON_SPACING - gap - pull_left
        every = ", ".join(sel(k) for k in BUTTONS)
        every_img = ", ".join(img(k) for k in BUTTONS)
        out += f"""{box} {{
  min-height: {h - 2 * pad}px; padding: {pad}px {pad + pull_right}px {pad}px {pad + pull_left}px; border-radius: {radius}px;
  background-color: {p['capsuleFill']}; box-shadow: {edge};
}}
{box_bd} {{ background-color: transparent; }}
headerbar box.left, headerbar box.right {{ margin-top: {margin}px; margin-bottom: {margin}px; }}
headerbar box.left {{ margin-left: {inset - GTK_BAR_PADDING}px; }}
headerbar box.right {{ margin-right: {inset - GTK_BAR_PADDING}px; }}
.default-decoration.titlebar box.left {{ margin-left: {inset - GTK_DECORATION_PADDING}px; }}
.default-decoration.titlebar box.right {{ margin-right: {inset - GTK_DECORATION_PADDING}px; }}
headerbar box.left separator.titlebutton, headerbar box.right separator.titlebutton {{ min-width: 0; margin: 0; background: none; }}
{every} {{
  min-width: {b}px; min-height: {b}px; padding: 0; margin: 0 -{pull_right}px 0 -{pull_left}px; border: none; border-radius: 50%; background-color: transparent;
  background-repeat: no-repeat; background-position: center; background-size: {glyph}px {glyph}px;
  box-shadow: none; text-shadow: none; -gtk-icon-shadow: none; color: {p['capsuleInk']};
}}
{every_img} {{ opacity: 0; margin: 0; padding: 0; }}
headerbar box.left button.titlebutton.maximize:not(:last-child) {{ margin-right: -{pull_right + GTK3_BUTTON_SPACING}px; }}
headerbar box.right button.titlebutton.close:not(:first-child) {{ margin-left: -{pull_left + GTK3_BUTTON_SPACING}px; }}
"""
        for k in BUTTONS:
            disc, pressed = ((p["capsuleClose"], p["capsuleClosePressed"]) if k == "close"
                             else (p["capsuleAccent"], p["capsuleAccentPressed"]))
            out += f"{sel(k)} {{ background-image: {image(k, 'rest')}; }}\n"
            out += f"{sel(k, ':backdrop')} {{ background-image: {image(k, 'backdrop')}; }}\n"
            out += (f"{sel(k, ':hover')}, {sel(k, ':hover:backdrop')} {{ background-color: {disc}; "
                    f"background-image: {image(k, 'hover')}; }}\n")
            out += f"{sel(k, ':hover:active')}, {sel(k, ':hover:active:backdrop')} {{ background-color: {pressed}; }}\n"
        return out
    sel = lambda k, state="": (f"windowcontrols > button.image-button.{k}{state}, "  # noqa: E731
                               f"headerbar windowcontrols > button.image-button.{k}{state}")
    img = lambda k, state="": ", ".join(s + " > image" for s in sel(k, state).split(", "))  # noqa: E731
    every = ", ".join(sel(k) for k in BUTTONS)
    every_img = ", ".join(img(k) for k in BUTTONS)
    out += f"""windowcontrols {{
  min-height: {h - 2 * pad}px; padding: {pad}px; border-spacing: {gap}px; border-radius: {radius}px;
  margin-top: {margin}px; margin-bottom: {margin}px;
  background-color: {p['capsuleFill']}; box-shadow: {edge};
}}
windowcontrols:backdrop {{ background-color: transparent; }}
windowcontrols:hover {{ background-color: {p['capsuleHoverFill']}; box-shadow: {hover_edge}; }}
windowcontrols:hover:active {{ background-color: {p['capsulePressedFill']}; }}
windowcontrols.start, headerbar windowcontrols.start {{ margin-left: {inset - GTK_BAR_PADDING}px; }}
windowcontrols.end, headerbar windowcontrols.end {{ margin-right: {inset - GTK_BAR_PADDING}px; }}
{every} {{
  min-width: {b}px; min-height: {b}px; margin: 0; padding: 0; border: none; border-radius: 50%; background-color: transparent;
  background-repeat: no-repeat; background-position: center; background-size: {glyph}px {glyph}px;
  box-shadow: none; outline-offset: 0; color: {p['capsuleInk']};
}}
{every_img} {{
  opacity: 0; min-width: {glyph}px; min-height: {glyph}px; margin: 0; padding: 0; border: none; border-radius: 0;
  -gtk-icon-size: {glyph}px; box-shadow: none; background: none;
}}
"""
    for k in BUTTONS:
        disc, pressed = ((p["capsuleClose"], p["capsuleClosePressed"]) if k == "close"
                         else (p["capsuleAccent"], p["capsuleAccentPressed"]))
        out += f"{sel(k)} {{ background-image: {image(k, 'rest')}; }}\n"
        out += f"{sel(k, ':backdrop')} {{ background-image: {image(k, 'backdrop')}; }}\n"
        out += (f"{sel(k, ':hover')}, {sel(k, ':hover:backdrop')} {{ background-color: {disc}; "
                f"background-image: {image(k, 'hover')}; }}\n")
        out += f"{sel(k, ':hover:active')}, {sel(k, ':active')} {{ background-color: {pressed}; background-image: {image(k, 'hover')}; }}\n"
        out += f"{img(k, ':hover')}, {img(k, ':active')} {{ background: none; }}\n"
    return out


def focus_css(version, p):
    """The keyboard focus ring (cahier des charges R-8.3; docs/design-system.md section 11): control.focusOutline wide,
    control.focusGap off the shape, in the focus colour, opaque, keyboard focus only (GTK draws its outline only for a
    keyboard focus: GTK 3's focus-visible window state, GTK 4's :focus-visible)."""
    ring, wide, gap = p["focusRing"], p["focusWidth"], p["focusGap"]
    if version == 3:
        return f"""
/* Focus ring (R-8.3): {wide} px outside, {gap} px off the shape */
*:focus {{ outline-style: solid; outline-width: {wide}px; outline-offset: {gap}px; outline-color: {ring}; }}
entry:focus, spinbutton:not(.vertical):focus, spinbutton.vertical entry:focus, combobox entry:focus {{
  outline-style: solid; outline-width: {wide}px; outline-offset: {gap}px; outline-color: {ring};
}}
"""
    return f"""
/* Focus ring (R-8.3): {wide} px outside, {gap} px off the shape; one rule for every focus outline (specific enough to come
   after GTK's per-widget rules) */
*:focus:focus-visible:not(text):not(textview):not(:backdrop):not(:disabled) {{
  outline-style: solid; outline-width: {wide}px; outline-offset: {gap}px; outline-color: {ring};
}}
*:focus-within:not(:backdrop):not(:disabled):not(window) {{ outline-color: {ring}; }}
entry:focus-within, spinbutton:focus-within:not(.vertical), spinbutton.vertical > text:focus-within {{
  outline-style: solid; outline-width: {wide}px; outline-offset: {gap}px; outline-color: {ring};
}}
"""


# --- the shapes of the controls -------------------------------------------------------------------------------------------------

# An id no widget has. `:not(#…)` counts as an id, so a rule that carries it comes after every state GTK's own stylesheets give the
# same node (`switch:backdrop:disabled slider`, `scale.horizontal.marks-after:not(.marks-before) slider:hover`, …): one rule for a
# shape, whatever the state.
OWN = ":not(#grassfield)"
# The knob of the slider that has the keyboard (GTK 4): it wears the ring, as in Slider.qml, and nothing round the whole slider does.
KNOB_FOCUS = f"scale{OWN}:focus:focus-visible > trough > slider"
# The themes' rules for what lies over a picture or a video (GTK's .osd: always dark) take the dark appearance's values.
OSD = ".osd"
ROW = "row:selected:not(:backdrop)"


# --- the other widgets ----------------------------------------------------------------------------------------------------------

def surface_colours(tokens, p, hc=False):
    """The colours of the other widgets (surfaces_css) in one appearance, as CSS values: the overlays Grassfield.Ui's components lay on
    their ground (Button, ToolbarGroup, SegmentedControl, Files' TabBar, the Store's NoticeBar). Increase Contrast (`hc`) gives an edge
    to what has none and strengthens the separators."""
    dark = p["dark"]
    appearance, material, control = tokens["color"]["dark" if dark else "light"], tokens["material"], tokens["control"]
    toolbar, files = tokens["toolbar"], tokens["files"]
    fill, border, over, rule, shadow = (value(appearance[k]) for k in ("fill", "materialBorder", "hover", "separator", "shadow"))

    def level(token):
        return token["increaseContrast"] if hc else value(token)

    separator = level(material["separatorOpacity" if dark else "separatorOpacityLight"])
    edge = with_alpha(border, level(material["borderOpacity"]))
    plate = value(material["fillOpacity"])
    return {"ink": p["ink"], "soft": p["ink"] if hc else p["textSecondary"], "danger": value(appearance["danger"]),
            "bad": value(appearance["statusOff"]), "doubt": value(appearance["statusWarn"]),
            "ground": p["groundWindow"], "card": p["groundCard"], "bar": p["groundTitlebar"],
            "field": p["fieldBg"], "fieldText": p["fieldText"],
            "fieldEdge": "transparent" if dark and not hc else with_alpha(border, level(material["borderOpacity"])),
            "warnInk": p["warnInk"], "doneInk": p["doneInk"],
            "separator": with_alpha(rule, separator), "edge": edge if hc else "transparent",
            "fill": with_alpha(fill, plate if dark else value(material["fillOpacityLight"])),
            "hover": with_alpha(over, value(material["hoverOpacity"])), "pressed": with_alpha(over, value(control["pressedOpacity"])),
            "on": p["selection"], "onText": p["selectionText"], "off": p["inactiveSelection"], "line": p["accentLine"],
            "highlight": p["highlight"], "highlightText": p["highlightText"],
            "idle": with_alpha(fill, value(control["inactiveFillOpacityDark" if dark else "inactiveFillOpacity"])),
            # A strip of tabs: the track, the current tab, the text of the others, and the pill faintly under the pointer (Files' TabBar.qml)
            "track": with_alpha(fill, plate if dark else value(files["tabTrackOpacityLight"])),
            "tab": with_alpha(value(appearance["chipFill"]), plate if dark else value(files["tabPillOpacityLight"])),
            "tabText": p["ink"] if hc else value(appearance["textSecondary"]),
            "tabHover": with_alpha(value(appearance["chipFill"]), (plate if dark else value(files["tabPillOpacityLight"]))
                                   * value(material["hoverActiveFactor"]) * value(material["hoverOpacity"])),
            # A choice among a few: the raised pill (SegmentedControl.qml in an app window)
            "pill": with_alpha(fill, plate) if dark else p["groundWindow"], "pillEdge": edge if hc else with_alpha(border, separator),
            "pillShadow": with_alpha(shadow, value(control["knobShadowOpacity"])),
            # What is in a header bar: a capsule, flat, with a rim (RimmedCapsule.qml)
            "capsule": with_alpha(value(appearance["knob"]), value(toolbar["capsuleFillOpacityDark" if dark else "capsuleFillOpacity"])),
            "rim": edge if hc else with_alpha(p["ink"], value(toolbar["capsuleRimOpacity"])),
            "well": with_alpha(p["ink"], value(toolbar["fieldFillOpacityDark" if dark else "fieldFillOpacity"])),
            # A message over a page (the Store's NoticeBar.qml), and the ground of one that warns or says what failed
            "noticeRim": edge if hc else with_alpha(rule, separator * value(tokens["store"]["noticeRimContrast"])),
            "warned": with_alpha(value(appearance["statusWarn"]), plate), "failed": with_alpha(value(appearance["statusOff"]), plate)}


# The buttons GTK draws without a shape at rest, in a theme: a flat one, those of a list's rows, the close button of a bar.
def flat_buttons(version):
    row = "list > row" if version == 4 else "list row"
    return ("button.flat", "button.sidebar-button", "notebook > header > tabs > arrow", f"{row} button.image-button:not(.flat)",
            "infobar .close", "searchbar .close")


def states(version, buttons, state):
    """The selectors of GTK's own rules for some buttons in a state, so that each is replaced and the ones that outrank it stay."""
    ends = {"rest": ("", ":backdrop"), "hover": (":hover",),
            "down": (":active", ":checked", ":checked:hover", ":checked:active", ":backdrop:active", ":backdrop:checked")
            + ((".keyboard-activating",) if version == 4 else ()),
            "off": (":disabled", ":backdrop:disabled", ":disabled:active", ":disabled:checked", ":backdrop:disabled:active",
                    ":backdrop:disabled:checked")}[state]
    return ", ".join(button + end for button in buttons for end in ends)


def dimmed(version, tokens):
    """What is disabled dims, once and whole (Button.qml)."""
    off = value(tokens["material"]["disabledOpacity"])
    return f"opacity: {off};" if version == 3 else f"filter: opacity({off});"


def widgets_css(version, tokens, p, c):
    """Buttons, fields, menus and popovers of a GTK theme, from the tokens (docs/design-system.md sections 6.1, 12.6 to 12.8; the shared
    Button, TextField and MenuItem). GTK's built-in stylesheets draw them in literal greys that no @define-color reaches, so each state
    gets its rule. As in the apps an ordinary button has no border, a field has one in the light appearance, and Increase Contrast draws
    both (`c`: surface_colours)."""
    ink, field, ftext, fborder = p["ink"], p["fieldBg"], p["fieldText"], p["fieldBorder"]
    control, menu, highlight, popover = p["radiusControl"], p["radiusMenu"], p["radiusHighlight"], p["radiusPopover"]
    hl, hlt, sep, pad, row = p["highlight"], p["highlightText"], c["separator"], p["menuPadding"], p["menuRow"]
    edge, dim = c["edge"], dimmed(version, tokens)
    flat, plain = flat_buttons(version), "background-image: none; box-shadow: none;" + (" text-shadow: none; -gtk-icon-shadow: none;" if version == 3 else "")
    weight = value(tokens["typography"]["menuWeight"])
    primary, loss, link = ("button.suggested-action",), ("button.destructive-action",), ("button.link",)
    flat_primary, flat_loss = ("button.suggested-action.flat",), ("button.destructive-action.flat",)
    out = f"""
/* Widgets from the tokens (docs/design-system.md sections 6.1, 12.6 to 12.8) */
{states(version, ("button",), "rest")} {{ color: {ink}; background-color: {p["buttonBg"]}; border-color: {edge}; {plain} }}
button {{ border-radius: {control}px; font-weight: {weight}; }}
{states(version, ("button",), "hover")} {{ color: {ink}; background-color: {p["buttonHover"]}; border-color: {edge}; {plain} }}
{states(version, ("button",), "down")} {{ color: {ink}; background-color: {p["buttonActive"]}; border-color: {edge}; {plain} }}
{states(version, ("button",), "off")} {{ color: {ink}; background-color: {p["buttonBg"]}; border-color: {edge}; {plain} {dim} }}
{states(version, loss, "rest")}, {states(version, loss, "off")} {{ color: {c["danger"]}; background-color: {p["buttonBg"]}; border-color: {edge}; {plain} }}
{states(version, loss, "hover")} {{ color: {c["danger"]}; background-color: {p["buttonHover"]}; border-color: {edge}; {plain} }}
{states(version, loss, "down")} {{ color: {c["danger"]}; background-color: {p["buttonActive"]}; border-color: {edge}; {plain} }}
{states(version, primary, "rest")}, {states(version, primary, "off")} {{ color: {p["selectionText"]}; background-color: {p["selection"]}; border-color: {edge}; {plain} }}
{states(version, primary, "hover")} {{ color: {p["selectionText"]}; background-color: {p["selectionHover"]}; border-color: {edge}; {plain} }}
{states(version, primary, "down")} {{ color: {p["selectionText"]}; background-color: {p["selectionActive"]}; border-color: {edge}; {plain} }}
/* The accent is for the window that has the keyboard: behind it, the default button is a button (Button.qml) */
button.suggested-action:backdrop {{ color: {ink}; background-color: {p["buttonBg"]}; }}
{states(version, flat, "rest")}, {states(version, flat, "hover")}, {states(version, flat, "down")}, {states(version, flat, "off")} {{ color: inherit; }}
{states(version, (*flat, *link, *flat_primary, *flat_loss), "rest")}, {states(version, (*flat, *link, *flat_primary, *flat_loss), "off")} {{
  background-color: transparent; border-color: transparent; {plain}
}}
{states(version, (*flat, *flat_primary, *flat_loss), "hover")} {{ background-color: {c["hover"]}; border-color: transparent; {plain} }}
{states(version, (*flat, *flat_primary, *flat_loss), "down")} {{ background-color: {c["pressed"]}; border-color: transparent; {plain} }}
{states(version, link, "hover")}, {states(version, link, "down")} {{ background-color: transparent; border-color: transparent; {plain} }}
/* On a selected row: GTK gives every button there an edge in its own blue */
row:selected button:not(.flat) {{ border-color: {edge}; }}
{ROW} button.suggested-action:not(.flat) {{ border-color: {p["selectionText"]}; }}
{states(version, flat_primary, "rest")}, {states(version, flat_primary, "hover")}, {states(version, flat_primary, "down")}, {states(version, flat_primary, "off")} {{ color: {p["accentInk"]}; }}
{states(version, flat_loss, "rest")}, {states(version, flat_loss, "hover")}, {states(version, flat_loss, "down")}, {states(version, flat_loss, "off")} {{ color: {c["danger"]}; }}
"""
    follows = ("button{}", "combobox{} > box > button") if version == 3 else ("button{}", "combobox{} > box > button", "dropdown{} > button", "menubutton{} > button")
    places = ((":not(:first-child)", "left"),) if version == 3 else ((":not(:first-child):dir(ltr)", "left"), (":not(:last-child):dir(rtl)", "left"))
    beside = [(", ".join(f".linked:not(.vertical) > {kind.format(place)}" for kind in follows), side) for place, side in places]
    out += "".join(f"{where} {{ border-{side}-color: {sep if edge == 'transparent' else edge}; }}\n" for where, side in beside)
    out += f".linked.vertical > button:not(:first-child) {{ border-top-color: {sep if edge == 'transparent' else edge}; }}\n"
    if version == 3:
        fields = "entry, spinbutton:not(.vertical), spinbutton.vertical entry"
        backs = "entry:backdrop, spinbutton:not(.vertical):backdrop, spinbutton.vertical entry:backdrop"
        offs = "entry:disabled, entry:backdrop:disabled, spinbutton:not(.vertical):disabled, spinbutton:not(.vertical):backdrop:disabled"
        hints, inner = "", f"spinbutton{OWN}:not(.vertical) entry"
        wrong = lambda kind: f"entry.{kind}, entry.{kind}:backdrop, spinbutton.{kind}:not(.vertical)"  # noqa: E731
        icons, ring = "entry image, spinbutton:not(.vertical) image", "box-shadow: none;"
    else:
        fields = "entry, spinbutton:not(.vertical), spinbutton.vertical > text, passwordentry, searchbar entry"
        backs = "entry:backdrop, spinbutton:backdrop:not(.vertical), spinbutton.vertical > text:backdrop"
        offs = "entry:disabled, spinbutton:disabled:not(.vertical), spinbutton.vertical > text:disabled, entry:backdrop:disabled, spinbutton:backdrop:disabled:not(.vertical)"
        hints = f"entry > text > placeholder, text > placeholder {{ color: {p['placeholder']}; font-style: normal; opacity: 1; }}\n"
        inner = f"spinbutton{OWN}:not(.vertical) > text"
        wrong = lambda kind: f"entry.{kind}, spinbutton.{kind}:not(.vertical), spinbutton.vertical > text.{kind}"  # noqa: E731
        icons, ring = "entry > image, spinbutton:not(.vertical) > image", "box-shadow: none;"
    # A stepper at its limit: GTK 4 dims its sign by itself, and the field that is off dims as a whole. In GTK 3 the steppers are no widgets and
    # CSS gives them no opacity: the sign's colour is the dimmed one, unless the field dims.
    spent = (f"""spinbutton{OWN} button:disabled {{ color: {with_alpha(c['soft'], value(tokens['material']['disabledOpacity']))}; }}
spinbutton{OWN}:not(.vertical):disabled button {{ color: {c['soft']}; }}""" if version == 3 else f"spinbutton{OWN} > button:disabled {{ filter: none; }}")
    steppers = f"spinbutton{OWN} {'' if version == 3 else '> '}button"
    out += f"""{fields} {{
  color: {ftext}; background-color: {field}; background-image: none; border-color: {fborder}; border-radius: {control}px; {ring}
}}
{backs} {{ color: {ftext}; background-color: {field}; border-color: {fborder}; }}
{offs} {{ color: {ftext}; background-color: {field}; border-color: {fborder}; {dim} }}
{wrong("error")} {{ color: {c["danger"]}; border-color: {p["statusOff"]}; }}
{wrong("warning")} {{ border-color: {p["statusWarn"]}; }}
{hints}{icons} {{ color: {c["soft"]}; }}
{inner} {{ background: none; border: none; box-shadow: none; }}
{steppers}, {steppers}:backdrop, {steppers}:disabled {{ color: {c["soft"]}; background-color: transparent; border-color: {sep}; {plain} }}
{spent}
{steppers}:hover {{ color: {ink}; background-color: {c["hover"]}; }}
{steppers}:active {{ color: {ink}; background-color: {c["pressed"]}; }}
"""
    if version == 3:
        return out + f"""menu, .menu, .context-menu {{ padding: {pad}px; border-radius: {menu}px; border: {"none" if edge == "transparent" else f"1px solid {edge}"}; }}
.csd.popup decoration {{ border-radius: {menu}px; }}
menu menuitem, .menu menuitem, .context-menu menuitem {{ border-radius: {highlight}px; min-height: {row - 8}px; }}
menu menuitem:hover, .menu menuitem:hover, .context-menu menuitem:hover {{ color: {hlt}; background-color: {hl}; }}
menu menuitem:hover label, .menu menuitem:hover label, .context-menu menuitem:hover label {{ color: {hlt}; }}
menubar > menuitem:hover {{ color: {hlt}; background-color: {hl}; border-radius: {control}px; box-shadow: none; }}
menubar, menubar:backdrop {{ color: {ink}; background-color: {c["bar"]}; box-shadow: inset 0 -1px {sep}; }}
popover.background {{ border-radius: {popover}px; border-color: {sep}; }}
modelbutton.flat:hover, modelbutton.flat:selected {{ color: {hlt}; background-color: {hl}; border-radius: {highlight}px; }}
"""
    return out + f"""{POPOVER.format("contents")} {{ border-radius: {popover}px; border-color: transparent; box-shadow: 0 0 0 1px {sep}; }}
{POPOVER.format("arrow")} {{ border-color: {sep}; box-shadow: none; }}
popover.menu{OWN} > contents {{ border-radius: {menu}px; padding: {pad}px; }}
popover.menu modelbutton, popover.menu > contents > * > * > modelbutton {{ border-radius: {highlight}px; min-height: {row}px; }}
popover.menu modelbutton:hover, popover.menu modelbutton:selected, popover.menu modelbutton:focus {{ color: {hlt}; background-color: {hl}; }}
popover.menu modelbutton:hover accelerator, popover.menu modelbutton:selected accelerator {{ color: {hlt}; }}
popover.menu listview > row, popover.menu list > row {{ border-radius: {highlight}px; min-height: {row}px; }}
popover.menu{OWN} listview > row:selected, popover.menu{OWN} list > row:selected {{ color: {ink}; background: none; }}
popover.menu{OWN} listview > row:hover, popover.menu{OWN} list > row:hover {{ color: {hlt}; background-color: {hl}; }}
"""


# The nodes GTK 4 and libadwaita put in a header bar, by the same names.
def bar_items(version):
    """What an application puts in its header bar: (each button, each group of linked ones, those one step deeper, which are as high as
    the widget that holds them). The title buttons are none of them."""
    bar = f"headerbar{OWN}"
    if version == 3:
        places = (bar, f"{bar} > box:not(.linked):not(.left):not(.right)")
        return ([f"{place} > {kind}:not(.titlebutton)" for place in places for kind in ("button", "widget > button")]
                + [f"{place} > combobox > .linked > button" for place in places],
                [f"{place} > .linked" for place in places], [])
    starts = [f"{bar} box.{side}" for side in ("start", "end")]
    near = starts + [f"{place} > box:not(.linked)" for place in starts]
    deep = near
    if version == "sheet":
        # A box, a stack or a widget of an application of libadwaita's may hold them, up to three deep: never what shapes its own buttons, nor
        # a popover. Few kinds go that far: each selector is read at every application's start.
        holder = " > *" + "".join(f":not({kind})" for kind in (".linked", "popover", "menubutton", "splitbutton", "dropdown", "combobox", "windowcontrols",
                                                               "spinbutton", "stackswitcher", "viewswitcher"))
        deep = starts + [place + holder * depth for place in starts for depth in (1, 2, 3)]
    return ([f"{place} > button" for place in deep] + [f"{place} > {kind}" for place in starts for kind in ("dropdown > button", "combobox > box > button")],
            [f"{place} > .linked" for place in near] + [f"{bar} stackswitcher"] + ([f"{place} > splitbutton" for place in deep] if version == "sheet" else []),
            [f"{place} > menubutton > button" for place in deep])


def surfaces_css(version, tokens, c):
    """The widgets that hold or order others, as the apps draw them, on GTK's nodes: what is in a header bar (docs/design-system.md
    section 12.9: capsules as high as the title buttons'), tabs (Files' strip), a stack's switcher (SegmentedControl), the calendar, the
    headers of a table, the rows of a sidebar, bars, frames and messages. `version` is 3, 4 or "sheet"; `c` comes from surface_colours
    (the sheet: the same names as its own named colours)."""
    v3, sheet = version == 3, version == "sheet"
    files, control, radius, toolbar, window, typo = (tokens[k] for k in ("files", "control", "radius", "toolbar", "window", "typography"))
    title, text = value(typo["titleWeight"]), value(typo["menuWeight"])
    small = percent(round(value(typo["captionSize"]) / value(typo["bodySize"]), 3))
    line = value(control["borderWidth"])
    plain = "background-image: none; border: none; box-shadow: none;" + (" text-shadow: none; -gtk-icon-shadow: none;" if v3 else "")
    child = " " if v3 else " > "
    rows = value(radius["highlight"])

    # --- a header bar
    high, wide, inset = value(toolbar["groupButton"]), value(toolbar["groupButtonWidth"]), value(toolbar["buttonInset"])
    push = value(control["pushPadding"])
    around = f"calc({(GTK_BAR_HEIGHT - high) // 2}px - {ADW_BAR_PADDING})" if sheet else f"{(GTK_BAR_HEIGHT - high) // 2}px"
    within = f"{(GTK_BUTTON_HEIGHT - high) // 2}px"
    # A title of two lines in an application's own box: no higher than the toolkit's two lines, which are smaller, or the bar grows.
    pitch = lambda role: "" if v3 else f" margin-top: -{line}px; margin-bottom: -{line}px;"  # noqa: E731
    single, groups, nested = bar_items(version)
    every = single + nested

    def of(items, state=""):
        return ", ".join(item + state for item in items)

    # A field that an application put in a box of its own keeps its height: what it holds may need it (the search of GNOME Files).
    entries = ", ".join([f"headerbar{OWN} entry"] if v3 else [f"headerbar{OWN} box.start > entry", f"headerbar{OWN} box.end > entry"])
    members = [f"{group} > {kind}" for group in groups for kind in ("button", "menubutton > button")]

    def saying(name, state=""):
        """The buttons of a bar that say what they do, wherever they are in it: over every rule for their place."""
        kinds = ("button{}",) if v3 else ("button{}", "menubutton{} > button", "splitbutton{} > button", "splitbutton{} > menubutton > button")
        return ", ".join(f"headerbar{OWN}{OWN} {kind.format(f'.{name}{state}')}" for kind in kinds)
    rim = f"inset 0 0 0 {line}px {c['rim']}"
    out = f"""
/* What is in a header bar: a flat capsule as high as the title buttons' (docs/design-system.md section 12.9) */
{of(every)} {{
  min-height: {high}px; min-width: {GTK_BAR_ICON}px; margin: {around} 0; padding: 0 {push}px; {plain}
  border-radius: {high // 2}px; color: {c['ink']}; background-color: {c['capsule']}; box-shadow: {rim}; font-weight: {text};
}}
"""
    if nested:
        out += f"{of(nested)} {{ margin: {within} 0; }}\n"
    out += f"""{of(every, '.image-button')} {{ min-width: {wide}px; padding: 0; }}
{of(every, ':hover')} {{ background-image: image({c['hover']}); }}
{of(every, ':active')}, {of(every, ':checked')} {{ background-image: image({c['pressed']}); }}
{of(groups)} {{ margin: {around} 0; border-radius: {high // 2}px; background-color: {c['capsule']}; box-shadow: {rim}; }}
{of(members)} {{
  min-height: {high - 2 * inset}px; min-width: {GTK_BAR_ICON}px; margin: {inset}px; padding: 0 {push - inset}px; {plain}
  border-radius: {high // 2 - inset}px; color: {c['ink']}; background-color: transparent; font-weight: {text};
}}
{of(members, '.image-button')} {{ min-width: {wide - 2 * inset}px; padding: 0; }}
{of(members, ':hover')} {{ background-color: {c['hover']}; }}
{of(members, ':active')}, {of(members, ':checked')} {{ background-color: {c['pressed']}; box-shadow: none; }}
{saying('suggested-action', ':not(:backdrop)')} {{ color: {c['onText']}; background-color: {c['on']}; box-shadow: none; }}
{saying('suggested-action', ':not(:backdrop):hover')} {{ background-image: image({c['hover']}); }}
{saying('destructive-action')} {{ color: {c['danger']}; }}
headerbar{OWN} entry {{ border: none; border-radius: {high // 2}px; background-color: {c['well']}; box-shadow: inset 0 0 0 {line}px {c['edge']}; }}
{entries} {{ min-height: {high}px; margin-top: {around}; margin-bottom: {around}; }}
{of([f'{group} > entry' for group in groups])} {{ min-height: {high - 2 * inset}px; margin: {inset}px; background-color: transparent; box-shadow: none; }}
headerbar .title{', windowtitle .title' if sheet else ''} {{ font-weight: {title}; font-size: {percent(round(value(window['titleSize']) / value(typo['bodySize']), 3))};{pitch('title')} }}
headerbar .subtitle{', windowtitle .subtitle' if sheet else ''} {{ font-weight: {text}; font-size: {percent(round(value(typo['calloutSize']) / value(typo['bodySize']), 3))};{pitch('callout')} color: {c['soft']}; opacity: 1; }}
"""

    # --- tabs
    tall, pill = value(files["tabHeight"]), value(files["tabPillInset"])
    sides = value(files["tabBarInset"])
    over = (value(files["tabBarHeight"]) - tall) // 2
    book = f"notebook{OWN} > header"
    flat_ends = ("top", "bottom")
    row = value(tokens["sidebar"]["rowHeight"])
    track = ", ".join(f"{book}.{side} > tabs" for side in flat_ends)
    tab = lambda state="": ", ".join(f"{book}.{side} > tabs > tab{state}" for side in flat_ends)  # noqa: E731
    page = lambda state="": ", ".join(f"{book}.{side} > tabs > tab{state}" for side in ("left", "right"))  # noqa: E731
    out += f"""
/* Tabs: a capsule track, the current one a lighter pill (Files' TabBar.qml); at a side, the rows of a sidebar */
{book} {{ padding: {over}px {sides}px; background-color: transparent; background-image: none; border-color: {c['separator']}; }}
{book}.left, {book}.right {{ padding: {sides}px {over}px; }}
{book} > tabs {{ margin: 0; padding: 0; }}
{track} {{ border-radius: {tall // 2}px; background-color: {c['track']}; }}
{book} > tabs > tab {{ {plain} outline-offset: -{value(control['focusOutline'])}px; }}
{tab()} {{
  min-height: {tall - 2 * pill}px; margin: {pill}px; padding: 0 {value(tokens['spacing']['md'])}px; border-radius: {tall // 2 - pill}px;
  color: {c['tabText']}; background-color: transparent;
}}
{tab(':hover')} {{ background-color: {c['tabHover']}; }}
{tab(':checked')} {{ color: {c['ink']}; background-color: {c['tab']}; box-shadow: inset 0 0 0 {line}px {c['edge']}; }}
{page()} {{ min-height: {row}px; margin: 0; padding: 0 {value(tokens['spacing']['md'])}px; border-radius: {rows}px; color: {c['ink']}; background-color: transparent; }}
{page(':hover')} {{ background-color: {c['hover']}; }}
{page(':checked')} {{ color: {c['onText']}; background-color: {c['on']}; }}
{page(':checked:backdrop')} {{ color: {c['ink']}; background-color: {c['off']}; }}
notebook{OWN} > stack:not(:only-child) {{ background-color: transparent; }}
notebook{OWN}.frame {{ border-color: {c['separator']}; }}
"""

    # --- a choice among a few
    stack = ".stack-switcher" if v3 else "stackswitcher"
    seg, corner = value(control["segmentPillInset"]), value(radius["control"])
    in_seg = GTK_BUTTON_HEIGHT - 2 * seg
    raised = (f"inset 0 0 0 {line}px {c['pillEdge']}, 0 {value(control['knobShadowOffsetY'])}px {value(control['knobShadowBlur'])}px {c['pillShadow']}")
    out += f"""
/* A choice among a few: a raised pill in a track (SegmentedControl.qml) */
{stack}{OWN} {{ border-radius: {corner}px; background-color: {c['fill']}; box-shadow: inset 0 0 0 {line}px {c['edge']}; }}
{stack}{OWN} > button {{
  min-height: {in_seg}px; margin: {seg}px; padding-top: 0; padding-bottom: 0; {plain} border-radius: {corner - seg}px;
  color: {c['ink']}; background-color: transparent; font-weight: {text};
}}
{stack}{OWN} > button:hover {{ background-color: {c['hover']}; }}
{stack}{OWN} > button:checked {{ background-color: {c['pill']}; box-shadow: {raised}; }}
"""

    # --- the calendar
    weight = value(window["activeLineHeight"])
    today = f"background-image: image({{}}); background-size: 50% {weight}px; background-position: center 92%; background-repeat: no-repeat;"
    out += "\n/* The calendar: the chosen day is a selection, today is in bold over the horizon line (the calendar widget) */\n"
    if v3:
        out += f"""calendar{OWN} {{ color: {c['ink']}; background-color: transparent; border-color: {c['separator']}; border-radius: {value(radius['group'])}px; }}
calendar{OWN}.header {{ border: none; font-weight: {title}; }}
calendar{OWN}.button {{ color: {c['soft']}; background-color: transparent; }}
calendar{OWN}.button:hover {{ color: {c['ink']}; }}
calendar{OWN}.highlight, calendar{OWN}:indeterminate {{ color: {c['soft']}; }}
calendar{OWN}:selected {{ color: {c['onText']}; background-color: {c['on']}; border-radius: {rows}px; }}
calendar{OWN}:selected:backdrop {{ color: {c['ink']}; background-color: {c['off']}; }}
"""
    else:
        day = f"calendar{OWN} > grid > label"
        out += f"""calendar{OWN} {{ color: {c['ink']}; background-color: transparent; border-color: {c['separator']}; border-radius: {value(radius['group'])}px; }}
calendar{OWN} > header {{ border: none; }}
calendar{OWN} > header label {{ font-weight: {title}; }}
calendar{OWN} > header > button {{ {plain} border-radius: {corner}px; background-color: transparent; }}
calendar{OWN} > header > button:hover {{ background-color: {c['hover']}; }}
{day}.day-name, {day}.week-number, {day}.day-number.other-month {{ color: {c['soft']}; }}
{day}.day-number {{ border-radius: {rows}px; }}
{day}.day-number.today {{ font-weight: {title}; box-shadow: none; {today.format(c['line'])} }}
{day}.day-number:checked {{ background-color: {c['fill']}; }}
{day}.day-number:selected {{ color: {c['onText']}; background-color: {c['on']}; }}
{day}.day-number.today:selected {{ {today.format(c['onText'])} }}
{day}.day-number:selected:backdrop {{ color: {c['ink']}; background-color: {c['off']}; }}
{day}.day-number.today:selected:backdrop {{ {today.format(c['line'])} }}
"""

    # --- tables, lists and sidebars
    heads = f"treeview{OWN} header button" if v3 else f"columnview{OWN} > header > button, treeview{OWN} > header > button"
    each = lambda state: ", ".join(s + state for s in heads.split(", "))  # noqa: E731
    out += f"""
/* A table's headers (Files' list, Activity's processes), a sidebar's rows (SidebarRow.qml) */
{heads} {{
  min-height: {value(files['listHeaderHeight']) - line}px; padding: 0 {value(tokens['spacing']['sm'])}px; {plain} border-radius: 0;
  border-style: none solid solid none; border-width: {line}px; border-color: {c['separator']};
  color: {c['soft']}; background-color: {c['ground']}; font-weight: {text};{f" font-size: {small};" if v3 else ""}
}}
{each(':last-child')} {{ border-right-style: none; }}
{each(':hover')} {{ color: {c['ink']}; background-image: image({c['hover']}); }}
{each(':active')} {{ color: {c['ink']}; background-image: image({c['pressed']}); }}
"""
    if not v3:
        out += f"columnview{OWN} > header > button > box, treeview{OWN} > header > button > box {{ color: inherit; font-weight: {text}; font-size: {small}; }}\n"
        out += f"columnview > listview > row, gridview > child, flowbox > flowboxchild {{ border-radius: {rows}px; }}\n"
        out += f"columnview{OWN} > listview > row > cell:selected {{ background: none; }}\n"
    side = [f"{place} row" for place in (f"stacksidebar{OWN}", f"placessidebar{OWN}", *((f".sidebar{OWN} list",) if v3 else ()))]
    side += [] if v3 else [f".navigation-sidebar{OWN} > {kind}" for kind in ("row", "child", "flowboxchild")]
    of_side = lambda state: ", ".join(s + state for s in side)  # noqa: E731
    lines = [s for s in side if s.endswith("row")]
    out += f"""{of_side('')} {{ border-radius: {rows}px; }}
{', '.join(lines)} {{ min-height: {row}px; }}
{of_side('.activatable:hover')} {{ background-color: {c['hover']}; }}
{of_side(':selected')}, {of_side(':selected:hover')} {{ color: {c['onText']}; background-color: {c['on']}; box-shadow: none; }}
{of_side(':selected:backdrop')} {{ color: {c['ink']}; background-color: {c['off']}; }}
"""
    if v3:
        gap = value(tokens["spacing"]["xs"])
        out += f"{', '.join(lines)} {{ margin: 0 {gap}px; }}\n"
        out += f"stacksidebar{OWN} row {{ padding: 0 {value(tokens['spacing']['sm'])}px; }}\n"
        out += f"stacksidebar{OWN} row:not(:selected):not(:hover) {{ background-color: transparent; }}\n"
        out += f"stacksidebar{OWN} list > separator, stacksidebar{OWN} row separator {{ min-height: 0; background: none; }}\n"
        out += f"stacksidebar{OWN} list, placessidebar{OWN} list, .sidebar{OWN} list {{ padding: {gap}px 0; border-color: {c['separator']}; }}\n"

    # --- bars, frames, messages
    bars = "actionbar > revealer > box, searchbar > revealer > box" + (", toolbar, .toolbar:not(.osd), .inline-toolbar, .location-bar" if v3 else ", .toolbar:not(.osd)" if not sheet else "")
    if not sheet:
        away = ", ".join(s + ":backdrop" for s in bars.split(", "))
        status, lines = "statusbar, " if v3 else "", "separator:not(.spacer):not(.selection-mode)"
        # GTK 3 paints the line between two panes twice: an opaque colour stays itself.
        between = laid(c["ground"], c["separator"]) if v3 else c["separator"]
        frames = ("frame > border, frame > border:backdrop, scrolledwindow.frame, scrolledwindow.frame:backdrop, .frame, .frame:backdrop, viewport.frame"
                  if v3 else "frame, .frame, scrolledwindow.frame")
        out += f"""
/* Bars, frames and lines */
{bars}, {away} {{ color: {c['ink']}; background-color: {c['bar']}; background-image: none; border-color: {c['separator']}; }}
{status}{frames} {{ border-color: {c['separator']}; }}
{lines}{", separator.sidebar.selection-mode" if v3 else ""} {{ background-color: {c['separator']}; background-image: none; }}
paned > {lines} {{ background-color: transparent; background-image: image({between}); }}
paned > {lines}.wide {{ background-color: {c['ground']}; background-image: image({between}), image({between}); }}
paned > {lines}:selected {{ background-image: image({c['line']}); }}
separator.spacer{"" if version == 3 else f", button.font{OWN} separator"} {{ background: none; }}
headerbar, headerbar:backdrop, .titlebar:not(headerbar) {{ border-color: {c['separator']}; box-shadow: none; }}
label.error, label.error:disabled, label.error:backdrop {{ color: {c['danger']}; }}
label.warning, label.warning:backdrop {{ color: {c['warnInk']}; }}
label.success, label.success:backdrop {{ color: {c['doneInk']}; }}
{ROW} label.error, {ROW} label.warning, {ROW} label.success {{ color: {c['onText']}; }}
row.activatable:hover {{ background-color: {c['hover']}; }}
"""
        if v3:
            choosing = ", ".join(bar + state for bar in ("headerbar.selection-mode", ".titlebar.selection-mode:not(headerbar)") for state in ("", ":backdrop"))
            out += f"""/* A header bar while things are chosen in the page: the page shows it, the bar keeps its ground (GTK's is blue, under white texts) */
{choosing} {{ color: {c['ink']}; background-color: {c['bar']}; background-image: none; border-color: {c['separator']}; box-shadow: none; text-shadow: none; }}
headerbar.selection-mode button, headerbar.selection-mode button:backdrop {{ text-shadow: none; -gtk-icon-shadow: none; }}
"""
        if not v3:
            out += f"frame, .frame {{ border-radius: {value(radius['group'])}px; }}\n"
    said = [f"infobar{'' if v3 else OWN}.{kind} > revealer > box" for kind in ("info", "question", "other", "warning", "error")]
    out += f"""
/* A message across a window: the cards' ground, tinted when it warns or says what failed */
{', '.join(said)} {{ color: {c['ink']}; background-color: {c['card']}; background-image: none; border-bottom: {line}px solid {c['separator']}; box-shadow: none; }}
{said[3]} {{ background-image: image({c['warned']}); }}
{said[4]} {{ background-image: image({c['failed']}); }}
"""
    if v3:
        # GTK 3 has rules of their own for the buttons of a message.
        said_in = f"infobar{OWN} button"
        rest = f"border-color: {c['edge']}; {plain.replace('border: none; ', '')}"
        out += f"""infobar label, infobar label:backdrop {{ color: {c['ink']}; }}
{said_in}, {said_in}:backdrop {{ color: {c['ink']}; background-color: {c['fill']}; {rest} }}
{said_in}:hover {{ background-color: {c['fill']}; background-image: image({c['hover']}); }}
{said_in}:active, {said_in}:checked {{ background-color: {c['fill']}; background-image: image({c['pressed']}); }}
{said_in}.flat, {said_in}.close {{ background-color: transparent; border-color: transparent; }}
{said_in}.suggested-action:not(:backdrop), {said_in}.suggested-action:not(:backdrop) label {{ color: {c['onText']}; background-color: {c['on']}; }}
{said_in}.suggested-action:not(:backdrop) label {{ background-color: transparent; }}
{said_in}.destructive-action, {said_in}.destructive-action label {{ color: {c['danger']}; }}
{said_in}:disabled {{ opacity: {value(tokens['material']['disabledOpacity'])}; }}
"""
    return out



def control_colours(tokens, p, hc=False):
    """The colours of the controls' shapes in a theme (docs/design-system.md section 12.7; Toggle, CheckBox, RadioButton, Slider,
    ProgressBar, ScrollBar and Tooltip of Grassfield.Ui), as CSS values. Increase Contrast (`hc`) strengthens the edges, the line's track
    and the scroll bar, and outlines what is on and every knob, as those components do."""
    dark = p["dark"]
    control, material = tokens["control"], tokens["material"]
    appearance = tokens["color"]["dark" if dark else "light"]
    fill, edge, over, shadow = (value(appearance[k]) for k in ("fill", "materialBorder", "hover", "shadow"))

    def level(token):
        return token["increaseContrast"] if hc else value(token)

    off_edge = with_alpha(edge, level(control["offEdgeOpacity"]))
    on_line = with_alpha(edge, level(material["borderOpacity"])) if hc else None
    # White on the fill under control.knobMinContrast: the knob is outlined in the fill's text colour (Accent.js knobOutlined).
    on_edge = p["selectionText"] if knob_outlined(tokens, p["knob"], p["selection"]) else None
    return {"offTrack": with_alpha(fill, value(material["fillOpacity"]) if dark else value(control["toggleOffTrackOpacity"])),
            "offFill": with_alpha(fill, value(material["fillOpacity" if dark else "fillOpacityLight"])),
            "offEdge": off_edge, "knobOffEdge": None if dark and not hc else off_edge, "knobOnEdge": on_edge or on_line, "onLine": on_line,
            "hover": with_alpha(over, value(material["hoverOpacity"])), "pressed": with_alpha(over, value(control["pressedOpacity"])),
            "on": p["selection"], "mark": p["selectionText"],
            "onDisabled": with_alpha(p["selection"], value(material["disabledOpacity"])),
            "offEdgeDisabled": with_alpha(edge, round(level(control["offEdgeOpacity"]) * value(material["disabledOpacity"]), 3)),
            "knob": p["knob"], "knobPressed": value(appearance["knobPressed"]),
            "knobShadow": with_alpha(shadow, value(control["knobShadowOpacity"])),
            "knobLine": with_alpha(shadow, level(material["borderOpacity"])), "knobHover": with_alpha(shadow, value(material["borderOpacity"])),
            "line": p["accentLine"], "track": with_alpha(p["accentLine"], level(tokens["horizon"]["trackOpacity"])),
            "stop": with_alpha(p["ink"], value(control["sliderStopOpacity"])),
            "thumb": with_alpha(p["ink"], value(control["scrollbarPressedOpacity" if hc else "scrollbarThumbOpacity"])),
            "thumbPressed": with_alpha(p["ink"], value(control["scrollbarPressedOpacity"])),
            "idle": with_alpha(fill, value(control["inactiveFillOpacityDark" if dark else "inactiveFillOpacity"])),
            "idleTrack": with_alpha(fill, round(value(control["inactiveFillOpacityDark" if dark else "inactiveFillOpacity"])
                                                * level(tokens["horizon"]["trackOpacity"]), 3)),
            "tip": p["groundCard"], "tipText": p["ink"], "tipEdge": mix(p["groundCard"], p["ink"], level(material["borderOpacity"])) if hc else p["separator"]}


def check_boxes(version, state="", nodes=("check", "radio"), where="", in_cells=True):
    """The selectors of the check boxes and the radio buttons (`nodes`) in a state: a button's and a tree's cells', inside `where` (an
    ancestor's selector and a space), and not a menu's, which keeps the toolkit's marks. In GTK 4 a tree's cell has no parent to name, and
    libadwaita draws the round boxes of its selection mode itself."""
    button = {"check": "checkbutton", "radio": "radiobutton" if version == 3 else "checkbutton"}
    mode = ":not(.selection-mode)" if version == "sheet" else ""
    found = [f"{where}{button[node]}{OWN}{mode} {node}{state}" for node in nodes]
    if in_cells and (version == 3 or not where):
        found += [f"{where}treeview{OWN} {node}{state}" if version == 3 else f"{node}{OWN}:root{state}" for node in nodes]
    return ", ".join(found)


def cells(state=""):
    """The boxes of a tree's cells in GTK 4."""
    return ", ".join(f"{node}{OWN}:root{state}" for node in ("check", "radio"))


def knob_outlined(tokens, knob, fill):
    return contrast(knob, fill) < value(tokens["control"]["knobMinContrast"])


def sheet_colours(tokens):
    """The same for the libadwaita sheet, whose one file holds both appearances and lies over every GTK 4 application: the neutral
    ones are made from the text colour around the control, so they hold over a picture too; the line from libadwaita's accent
    variable, which the sheet sets to accentLine (LINE_MARKS; a plain GTK 4 application has none: its text colour); what is on keeps
    the toolkit's own fill (None), and what goes with that fill comes from the GTK 4 theme when there is one (sheet_hints_css)."""
    control, material = tokens["control"], tokens["material"]

    def ink(amount, colour="currentColor"):
        return f"color-mix(in srgb, {colour} {amount if isinstance(amount, str) else percent(amount)}, transparent)"

    line = "var(--accent-bg-color, @grassfield_accent_line)"
    shadow = value(tokens["color"]["light"]["shadow"])
    return {"offTrack": ink(value(control["toggleOffTrackOpacity"])), "offFill": ink(value(material["fillOpacityLight"])),
            "offEdge": ink("var(--grassfield-off-edge)"), "knobOffEdge": "@grassfield_knob_off_edge",
            "knobOnEdge": "var(--grassfield-knob-on-edge, @grassfield_knob_on_edge)", "onLine": "var(--grassfield-on-line, var(--grassfield-on-more, transparent))",
            "hover": ink(value(material["hoverOpacity"])), "pressed": ink(value(control["pressedOpacity"])),
            "hoverOn": ink(value(material["hoverOpacity"]), "@window_fg_color"), "pressedOn": ink(value(control["pressedOpacity"]), "@window_fg_color"),
            # libadwaita gives the variable, white over a picture; an application of GTK 4 alone, and without the theme, has none.
            "on": "var(--accent-bg-color, @grassfield_on)", "around": " color: inherit;",
            "knob": value(tokens["color"]["light"]["knob"]), "knobPressed": value(tokens["color"]["light"]["knobPressed"]),
            "knobShadow": with_alpha(shadow, value(control["knobShadowOpacity"])),
            "knobLine": ink("var(--grassfield-edge)", shadow), "knobHover": with_alpha(shadow, value(material["borderOpacity"])),
            "line": line, "track": f"color-mix(in srgb, {line} var(--grassfield-track), transparent)",
            "stop": ink(value(control["sliderStopOpacity"])),
            "thumb": ink("var(--grassfield-thumb)"), "thumbPressed": ink(value(control["scrollbarPressedOpacity"])),
            "idle": "@grassfield_idle", "idleTrack": "color-mix(in srgb, @grassfield_idle var(--grassfield-track), transparent)",
            "tip": "@popover_bg_color", "tipText": "@popover_fg_color", "tipEdge": ink("var(--grassfield-edge)", "@popover_fg_color")}


def percent(x):
    return f"{num(x * 100)}%"


def controls_css(version, tokens, c, mark):
    """The shapes of Grassfield.Ui's controls on GTK's nodes (docs/design-system.md sections 12.7 and 12.22): the switch, the check
    box and the radio button, the slider, the progress and level bars (the horizon line), the scroll bar and the tooltip. `version`
    is 3 or 4 (`c` from control_colours) or "sheet" (sheet_colours); mark(name) is the
    image of a check box's mark.

    GTK gives a switch's knob half of the inside of its track: the knob (control.toggleKnobWidth) is wider than that half, so it goes
    past it by `past` on both sides, and the track's padding takes that back; `half` is that half. A switch drawn under density.minHit answers in the room
    around it (R-5.4.3): that room is a clear border, which the focus ring and the margin take back at the sides."""
    control, radius = tokens["control"], tokens["radius"]
    get = lambda name: value(control[name])  # noqa: E731
    w, h, kw, kh = (get(k) for k in ("toggleWidth", "toggleHeight", "toggleKnobWidth", "toggleKnobHeight"))
    hit = value(tokens["density"]["minHit"])
    room, inset = (hit - h) // 2, (h - kh) // 2
    past = (2 * kw - (w - 2 * inset)) / 2
    half = w / 2 - inset - past
    gap = value(control["focusGap"])
    box, line = get("checkBoxSize"), get("borderWidth")
    thin, thick = value(tokens["horizon"]["thickness"]), get("sliderTrackCompact")
    sw, sh, stop = get("sliderKnobWidth"), get("sliderKnob"), get("sliderStopSize")
    # GTK 4 keeps the knob inside the line; GTK 3 centres it on the line's ends, which then leave room for half of it.
    ends = SCALE_ROOM + (sw // 2 if version == 3 else 0)
    bar, lane, shortest = get("scrollbarWidth"), get("scrollbarInset"), get("scrollbarMinLength")
    air = (get("progressHeight") - thin) // 2
    off = value(tokens["material"]["disabledOpacity"])
    dim = f"opacity: {off};" if version == 3 else f"filter: opacity({off});"
    flat = "background-image: none; border: none; text-shadow: none; -gtk-icon-shadow: none;" if version == 3 else "background-image: none; border: none;"

    # GTK keeps a drawing on each half of the track, for high contrast: as large as the knob at most, or the switch grows round it. GTK 3
    # has no size for it, only a margin.
    unseen = (f"margin: -{(ICON_SIZE - kh) // 2}px -{math.ceil((ICON_SIZE - half) / 2)}px;" if version == 3 else
              f"margin: 0; padding: 0; -gtk-icon-size: {min(kh, int(half))}px;")

    def in_bar(bars, height):
        """The room above and under a switch in a bar, whose widgets are all as high as the bar."""
        around = f"{(height - hit) // 2}px"
        if version == "sheet" and height == GTK_BAR_HEIGHT:
            around = f"calc({around} - {ADW_BAR_PADDING})"
        return f"{', '.join(f'{b} {switch}' for b in bars)} {{ margin-top: {around}; margin-bottom: {around}; }}"

    def knob(*edges):
        """A knob's shadows: its edges inside, the first one over the others, and its soft shadow."""
        drawn = "".join(f"inset 0 0 0 {line}px {edge}, " for edge in edges if edge)
        return f"box-shadow: {drawn}0 {get('knobShadowOffsetY')}px {get('knobShadowBlur')}px {c['knobShadow']};"

    def paint(colour):
        return f" background-color: {colour};" if colour else ""

    # GTK 3 has one node more (`contents`) in the sliders and the scroll bars: the descendants are named, not the children.
    switch = f"switch{OWN}"
    every = functools.partial(check_boxes, version)
    scale, progress, level = f"scale{OWN}:not(.color)", f"progressbar{OWN}:not(.osd)", f"levelbar{OWN}"
    scroll, tip = f"scrollbar{OWN}", f"tooltip{OWN}"
    on_edge = f"inset 0 0 0 {line}px {c['onLine']}" if c["onLine"] else "none"
    around = c.get("around", "")
    # Over a picture what is on keeps its fill: a neutral one would not show on every picture.
    lit = c["on"]
    osd_on = "".join(f"{OSD} {switch}:checked:backdrop, {check_boxes(version, state, where=OSD + ' ', in_cells=False)} {{ background-color: {lit}; }}\n"
                     for state in (":checked:backdrop", ":indeterminate:backdrop"))
    out = f"""
/* The shapes of the controls (docs/design-system.md sections 12.7 and 12.22; Grassfield.Ui) */
{switch} {{
  margin: 0 -{room}px; border: {room}px solid transparent; padding: {inset}px {num(inset + past)}px; border-radius: {hit // 2}px;
  background-clip: padding-box; background-image: none; outline-offset: {gap - room}px;{f" -gtk-outline-radius: {h // 2 + gap}px;" if version == 3 else ""}
}}
{switch}:not(:checked) {{{around}{paint(c['offTrack'])} box-shadow: inset 0 0 0 {line}px {c['offEdge']}; }}
{switch}:checked {{{paint(c['on'])} box-shadow: {on_edge}; }}
{switch}:hover {{ background-image: image({c['hover']}); }}
{switch}:active {{ background-image: image({c['pressed']}); }}
{in_bar(('actionbar', 'searchbar', '.toolbar'), GTK_BUTTON_HEIGHT)}
{in_bar(('headerbar',), GTK_BAR_HEIGHT)}
{switch} slider {{
  min-width: {kw}px; min-height: {kh}px; margin: 0 -{num(past)}px; border-radius: {kh // 2}px; {flat}{paint(c['knob'])} {knob(c['knobOffEdge'])}
}}
{switch}:checked slider {{ {knob(c['knobOnEdge'], c['onLine'] if version == 'sheet' else None)} }}
{switch} image {{ {unseen} }}
{every()} {{
  min-width: {box - 2 * line}px; min-height: {box - 2 * line}px; padding: 0; border: {line}px solid {c['offEdge']}; background-clip: padding-box;
  background-image: none; box-shadow: none; -gtk-icon-source: none;{f" -gtk-icon-size: {box - 2 * line}px;" if version != 3 else " -gtk-icon-shadow: none;"}
}}
{every(':not(:checked):not(:indeterminate)')} {{{around}{paint(c['offFill'])} }}
{every(nodes=('check',))} {{ border-radius: {get('checkRadius')}px; }}
{every(nodes=('radio',))} {{ border-radius: {box // 2}px; }}
{every(':hover')} {{ background-image: image({c['hover']}); }}
{every(':active')} {{ background-image: image({c['pressed']}); }}
{every(':checked')}, {every(':indeterminate')} {{{paint(c['on'])} background-clip: border-box; border-color: {c['onLine'] or c['on']}; }}
{every(':checked', ('check',))} {{ -gtk-icon-source: {mark('checkmark')}; }}
{every(':indeterminate')} {{ -gtk-icon-source: {mark('minus')}; }}
{every(':checked', ('radio',))} {{ -gtk-icon-source: {mark('dot')}; }}
{scale}.horizontal {{ padding-left: {ends}px; padding-right: {ends}px; }}
{scale}.vertical {{ padding-top: {ends}px; padding-bottom: {ends}px; }}
{scale} trough, {scale} highlight, {scale} fill {{
  min-width: {thin}px; min-height: {thin}px; margin: 0; border-radius: {num(thin / 2)}px; {flat} box-shadow: none;
}}
{scale} trough, {scale} fill {{{paint(c['track'])} }}
{scale} slider {{
  {flat}{paint(c['knob'])} {knob(c['knobLine'])} border-radius: {sh // 2}px;{' transform: none;' if version != 3 else ''}
}}
{scale}.horizontal slider {{ min-width: {sw}px; min-height: {sh}px; margin: -{(sh - thin) // 2}px 0; }}
{scale}.vertical slider {{ min-width: {sh}px; min-height: {sw}px; margin: 0 -{(sh - thin) // 2}px; }}
{scale}:hover slider {{ background-image: image({c['knobHover']}); }}
{scale} slider:active {{ background-image: none; background-color: {c['knobPressed']}; }}
{scale} marks indicator {{ min-width: {stop}px; min-height: {stop}px; border-radius: {num(stop / 2)}px;{paint(c['stop'])}{" color: transparent;" if version == 3 else ""} }}
{progress} trough, {progress} progress {{ border-radius: {num(thin / 2)}px; {flat} box-shadow: none; }}
{progress}.horizontal trough, {progress}.horizontal progress {{ min-height: {thin}px; }}
{progress}.vertical trough, {progress}.vertical progress {{ min-width: {thin}px; }}
{progress}.horizontal trough {{ margin: {air}px 0; }}
{progress}.vertical trough {{ margin: 0 {air}px; }}
{progress} progress {{ margin: 0; }}
{progress} trough {{{paint(c['track'])} }}
{progress} trough.empty progress {{ background: none; }}
{level} trough {{ padding: 0; {flat} background-color: transparent; box-shadow: none; }}
{level} block {{ {flat} box-shadow: none; }}
{level}.horizontal block {{ min-height: {thick}px; margin-top: 0; margin-bottom: 0; }}
{level}.vertical block {{ min-width: {thick}px; margin-left: 0; margin-right: 0; }}
{level} block, {level} block:dir(ltr), {level} block:dir(rtl) {{ border-radius: {thick // 2}px; }}
{level}.horizontal block.empty {{ min-height: {thin}px; margin-top: {(thick - thin) // 2}px; margin-bottom: {(thick - thin) // 2}px; }}
{level}.vertical block.empty {{ min-width: {thin}px; margin-left: {(thick - thin) // 2}px; margin-right: {(thick - thin) // 2}px; }}
{level} block.empty {{ border-radius: {num(thin / 2)}px;{paint(c['track'])} }}
{switch}:disabled, {scale}:disabled, {progress}:disabled, {level}:disabled {{ {dim} }}
/* The accent is for the window that has the keyboard (Appearance.accentShown): behind it, what is on turns neutral */
{switch}:checked:backdrop {{ background-color: {c['idle']}; }}
{switch}:checked:backdrop slider {{ {knob(c['onLine'])} }}
{every(':checked:backdrop')}, {every(':indeterminate:backdrop')} {{{around}{paint(c['offFill'])} background-clip: padding-box; border-color: {c['offEdge']}; }}
{scale}:backdrop trough, {scale}:backdrop fill {{ background-color: {c['idleTrack']}; }}
{scale}:backdrop highlight {{ background-color: {c['idle']}; }}
{osd_on}{scroll}, {scroll} trough, scrolledwindow junction{OWN} {{ margin: 0; padding: 0; border: none; background: none; box-shadow: none; outline: none; opacity: 1; }}
{scroll} slider {{
  min-width: {bar}px; min-height: {bar}px; margin: 0; border: {lane}px solid transparent; border-radius: {bar // 2 + lane}px;
  background-clip: padding-box;{paint(c['thumb'])} outline: none;
}}
{scroll}.vertical slider {{ min-height: {shortest}px; }}
{scroll}.horizontal slider {{ min-width: {shortest}px; }}
{scroll} slider:active {{{paint(c['thumbPressed'])} }}
{scroll} slider:disabled {{ background-color: transparent; }}
{tip} {{
  padding: {get('tooltipPaddingY') - line}px {get('tooltipPaddingX') - line}px; border: {line}px solid {c['tipEdge']}; border-radius: {value(radius['menu'])}px;
  color: {c['tipText']};{paint(c['tip'])} background-clip: border-box; box-shadow: none; text-shadow: none;
}}
"""
    if version == 3:
        # GTK 3 draws a switch's focus ring round its knob: off the track's edge, as GTK 4 draws it round the track.
        out += f"{switch} slider {{ outline-offset: {inset + gap}px; -gtk-outline-radius: {kh // 2 + inset + gap}px; }}\n"
        # GTK 3 pads the tooltip's box and text too, in white, and its window has a frame of its own.
        out += f"""{tip} * {{ padding: 0; color: {c['tipText']}; text-shadow: none; }}
{tip} > box {{ padding: 0 {get('tooltipPaddingX') - line - GTK3_TOOLTIP_MARGIN}px; }}
{tip} decoration {{ border-radius: {value(radius['menu'])}px; box-shadow: none; }}
{every(':disabled')} {{ border-color: {c['offEdgeDisabled']}; }}
{every(':checked:disabled')}, {every(':indeterminate:disabled')} {{ background-color: {c['onDisabled']}; border-color: transparent; }}
{every(':checked:disabled', ('check',))} {{ -gtk-icon-source: {mark('checkmark-off')}; }}
{every(':indeterminate:disabled')} {{ -gtk-icon-source: {mark('minus-off')}; }}
{every(':checked:disabled', ('radio',))} {{ -gtk-icon-source: {mark('dot-off')}; }}
"""
    else:
        # One ring (R-8.3), on the box of a check box or a radio button and on the knob of a slider, not round their text or their line.
        out += f"""checkbutton{OWN}, {scale}, {scale} trough {{ outline-style: none; }}
{scale} slider {{ outline: {get('focusOutline')}px solid transparent; outline-offset: {gap}px; }}
{every(':disabled')} {{ {dim} }}
checkbutton{OWN} {{ border-spacing: {get('checkBoxGap')}px; }}
"""
    if version == "sheet":
        out += f"{scale} highlight, {progress} progress {{{paint(c['line'])} }}\n"
        # The ink over what is on is the window's, not the mark's; a tree's cell has no parent to take a colour from.
        over_on = {state: f"{switch}:checked{state}, {every(f':checked{state}')}, {every(f':indeterminate{state}')}" for state in (":hover", ":active")}
        out += f"{over_on[':hover']} {{ background-image: image({c['hoverOn']}); }}\n{over_on[':active']} {{ background-image: image({c['pressedOn']}); }}\n"
        out += f"{cells(':not(:checked):not(:indeterminate)')} {{ color: var(--grassfield-cell-ink, @window_fg_color); }}\n"
    return out


# What GTK's sliders keep between the widget's side and the knob at the end of its travel (12 px of padding, a knob 9 px past it).
SCALE_ROOM = 3


# libadwaita pads its header bar above and under what is in it, where GTK 4's Default gives those margins to each widget: what the sheet
# takes off the margins it gives the capsule and the switches. A GTK 4 theme tells the sheet there is no such padding (sheet_hints_css).
ADW_BAR_PADDING = f"var(--grassfield-bar-padding, {(GTK_BAR_HEIGHT - GTK_BUTTON_HEIGHT) // 2}px)"


def from_theme(name, colour):
    """A colour or an image of the sheet: what the application's own GTK 4 theme gives under that name, else `colour`. The theme follows
    its name and the sheet the appearance the application asks for: the two differ in an application that forces one of them, whose text
    in the theme's ink would stand on the sheet's other ground."""
    return f"var(--theme-{name.removeprefix('grassfield_').replace('_', '-')}, {colour})"


# The names of libadwaita's among them.
SHEET_ASKS = ("accent_color", "window_bg_color", "window_fg_color", "card_bg_color", "popover_bg_color", "popover_fg_color", "destructive_color",
              "error_color", "warning_color", "success_color", "grassfield_accent_line", "grassfield_knob_off_edge", "grassfield_knob_on_edge")


def theme_gives(tokens, p, hc):
    """{name: value} of all the sheet may ask the theme for (from_theme): the sheet's named colours, the capsule and the marks."""
    disc = {"close": ("capsuleClose", "capsuleClosePressed")}
    capsule = {}
    for kind in BUTTONS:
        for name, key in zip(("disc", "pressed"), disc.get(kind, ("capsuleAccent", "capsuleAccentPressed"))):
            capsule[f"{kind}-{name}"] = p[key]
        capsule.update({f"{kind}-{state}": symbol_image(4, tokens, p, kind, state) for state in ("rest", "backdrop", "hover")})
    marks = {f"{name}-{role}": mark_image(4, tokens, name, p[key]) for name in MARKS for role, key in MARK_ROLES.items() if (name, role) != ("dot", "menu")}
    named = libadwaita_colours({**p, **sheet_knob(tokens, p)})
    surfaces = {k: v for k, v in surface_colours(tokens, p, hc).items() if k not in ("bar", "fieldText", "doneInk", "warnInk")}
    return {**{k: named[k] for k in SHEET_ASKS}, **surfaces, "focusRing": p["focusRing"], "link": p["link"],
            **{key: p[key] for key in ("capsuleFill", "capsuleEdge", "capsuleHoverFill", "capsuleHoverEdge", "capsulePressedFill")}, **capsule, **marks}


def sheet_hints_css(tokens, p, hc):
    """What a GTK 4 theme tells the libadwaita sheet, which lies over every GTK 4 application (user priority): its colours and images
    (from_theme), and the marks and the knob's edge that go with its own fill. An application of libadwaita does not read the theme, and
    the sheet falls back on those of the accent."""
    marks = "".join(f" --grassfield-{name}: {mark_image(4, tokens, name, p['selectionText'])};" for name in MARKS)
    edge = p["selectionText"] if knob_outlined(tokens, p["knob"], p["selection"]) else "transparent"
    given = "".join(f"  {from_theme(name, '')[4:-3]}: {colour};\n" for name, colour in theme_gives(tokens, p, hc).items())
    return f"""
/* For the sheet over the applications of GTK 4 (libadwaita.css): this theme's colours, and what goes with its fill */
:root {{
{given}}}
:root {{{marks} --grassfield-knob-on-edge: {edge}; --grassfield-bar-padding: 0px; --grassfield-field-line: 0px; }}
{ROW}, {cells(':selected:not(:backdrop)')} {{ --grassfield-on-line: {p['selectionText']}; --grassfield-cell-ink: {p['selectionText']}; }}
"""


def over_css(version, tokens, over, hc):
    """Buttons and fields over a picture or a video (GTK's .osd and its message over a page): the dark appearance's, on its opaque grounds, so
    that they read on every picture (`over`: its palette). The rules of an ordinary button would lay a light one there in some states."""
    c = surface_colours(tokens, over, hc)
    places = (OSD, ".app-notification")
    plain = "background-image: none; box-shadow: none;" + (" text-shadow: none; -gtk-icon-shadow: none;" if version == 3 else "")
    title = ("titlebutton",) if version == 3 else ("minimize", "maximize", "close")
    own = OWN + "".join(f":not(.{name})" for name in title)
    buttons = [f"{place} button{own}" for place in places] + [f"button{OSD}{own}"]
    clear, neutral = ("transparent", c["hover"], c["pressed"]), (over["buttonBg"], over["buttonHover"], over["buttonActive"])

    def put(name, state):
        return ", ".join(button + name + state for button in buttons)

    out = "\n/* Over a picture */\n"
    for name, ink, (rest, hover, down) in (("", over["ink"], neutral), (".destructive-action", c["danger"], neutral),
                                           (".suggested-action", over["selectionText"], (over["selection"], over["selectionHover"], over["selectionActive"])),
                                           (".flat", over["ink"], clear), (".link", over["link"], ("transparent",) * 3)):
        edge = "transparent" if rest == "transparent" else c["edge"]
        out += (f"{put(name, '')} {{ color: {ink}; background-color: {rest}; border-color: {edge}; {plain} }}\n"
                f"{put(name, ':hover')} {{ background-color: {hover}; }}\n{put(name, ':active')}, {put(name, ':checked')} {{ background-color: {down}; }}\n")
    child = "" if version == 3 else "> "
    fields = [f"{place} {kind}" for place in places for kind in ("entry", "spinbutton:not(.vertical)", f"spinbutton.vertical {child}{'entry' if version == 3 else 'text'}")]
    steppers = [f"{place}{OWN}{OWN} spinbutton {child}button" for place in places]
    return out + f"""{', '.join(field + state for field in fields for state in ('', ':backdrop'))} {{ color: {c['fieldText']}; background-color: {c['field']}; background-image: none; border-color: {c['fieldEdge']}; {plain} }}
{', '.join(steppers)} {{ color: {c['soft']}; background-color: transparent; border-color: {c['separator']}; }}
{', '.join(s + ':hover' for s in steppers)} {{ color: {c['ink']}; background-color: {c['hover']}; }}
{', '.join(s + ':active' for s in steppers)} {{ color: {c['ink']}; background-color: {c['pressed']}; }}
"""


def line_css(places):
    """The horizon line's two colours by place: (an ancestor's selector and a space or nothing, the filled part, the rest or None)."""
    fills = (f"scale{OWN}:not(.color) highlight", f"progressbar{OWN}:not(.osd) progress", f"levelbar{OWN} block.filled")
    tracks = (f"scale{OWN}:not(.color) trough", f"progressbar{OWN}:not(.osd) trough", f"levelbar{OWN} block.empty")
    return "".join(f"{', '.join(where + sel for sel in group)} {{ background-color: {colour}; }}\n"
                   for where, line, track in places for group, colour in ((fills, line), (tracks, track)) if colour)


def lines_elsewhere_css(tokens, p, over, hc):
    """The line on a selected row, in its text colour, and over a picture (`over`: the dark appearance's palette)."""
    track = tokens["horizon"]["trackOpacity"]["increaseContrast" if hc else "value"]
    return line_css([(f"{ROW} ", p["selectionText"], with_alpha(p["selectionText"], track)),
                     (f"{OSD} ", over["ink"], with_alpha(over["ink"], value(tokens["material"]["disabledOpacity"])))])


def leftovers_css(version, tokens, p, c):
    """What GTK draws in an accent of its own (its blue, its green where something may be dropped) or on a grey of its own, here and
    there: nothing of it is left in a Grassfield theme but a colour well's rings and the colours an application gives."""
    line, soft = p["accentLine"], c["soft"]
    chip, wide = value(tokens["radius"]["control"]), value(tokens["window"]["activeLineHeight"])
    band = with_alpha(p["highlight"], value(tokens["files"]["rubberBandOpacity"]))
    child = " " if version == 3 else " > "
    drop = f"inset 0 0 0 {wide}px {line}"
    dot = "-gtk-gradient(radial, center center, 0, center center, 0.5, to({0}), to(transparent))" if version == 3 else "radial-gradient(farthest-side, {0} 96%, transparent)"
    bands = (".rubberband, rubberband, .content-view rubberband, .content-view .rubberband, treeview.view rubberband, flowbox rubberband" if version == 3 else
             "rubberband, .content-view > rubberband, columnview.view > rubberband, treeview.view > rubberband, gridview > rubberband, flowbox > rubberband")
    rows = "placessidebar row" if version == 3 else "placessidebar .navigation-sidebar > row"
    switcher = ".stack-switcher" if version == 3 else "stackswitcher"
    out = f"""
/* What GTK draws in its own blue, green or grey elsewhere */
{bands} {{ border-color: {line}; background-color: {band}; }}
:not(decoration):not(window):drop(active), :not(decoration):not(window):drop(active):focus{"" if version == 3 else ", :not(decoration):not(window):drop(active):focus-within"} {{ border-color: {line}; box-shadow: {drop}; caret-color: {line}; }}
entry:drop(active), entry:drop(active):focus{"" if version == 3 else ", entry:drop(active):focus-within"}, spinbutton:drop(active):not(.vertical) {{ border-color: {line}; box-shadow: inset 0 0 0 1px {line}; }}
{rows}:drop(active):not(:disabled) {{ color: {c['ink']}; box-shadow: {drop}; }}
{rows}:drop(active):not(:disabled):selected {{ color: {p['selectionText']}; background-color: {p['selection']}; }}
{rows}.sidebar-placeholder-row {{ background-image: image({line}); }}
{rows}.sidebar-new-bookmark-row {{ color: {p['accentInk']}; }}
stacksidebar row.needs-attention > label, {switcher} > button.needs-attention > label, {switcher} > button.needs-attention > image {{
  background-image: {dot.format(line)};
}}
from {{ background-image: {dot.format(line).replace('96%', '0%').replace('0.5, to', '0.01, to')}; }}
to {{ background-image: {dot.format(line).replace('96%', '95%')}; }}
treeview.view acceleditor > label{"" if version == 3 else ", columnview.view acceleditor > label"} {{ color: {p['highlightText']}; background-color: {p['highlight']}; }}
treeview entry, treeview entry.flat {{ background-color: {p['groundView']}; border-color: {line}; }}
{"treeview entry:focus, treeview entry.flat:focus" if version == 3 else "treeview entry:focus-within, treeview entry.flat:focus-within"} {{ background-color: {p['groundView']}; border-color: {line}; }}
{"entry image, spinbutton:not(.vertical) image" if version == 3 else "entry > image, spinbutton:not(.vertical) > image"} {{ color: {soft}; }}
{"entry image:active, spinbutton:not(.vertical) image:active" if version == 3 else "entry > image:active, spinbutton:not(.vertical) > image:active"} {{ color: {c['ink']}; }}
.keycap{", .keycap:backdrop" if version == 3 else ""} {{ color: {c['ink']}; background-color: {p['groundCard']}; border-color: {c['separator']}; border-radius: {chip}px; box-shadow: inset 0 -{wide}px {c['separator']}; }}
.content-view{", .content-view:backdrop" if version == 3 else ""} {{ background-color: {p['groundView']}; }}
.content-view .tile:selected, .content-view .tile:active {{ background-color: {p['selection']}; }}
{"assistant .sidebar, assistant .sidebar:backdrop" if version == 3 else "window.assistant .sidebar"} {{ background-color: {p['groundSidebar']}; }}
{"assistant .sidebar label.highlight" if version == 3 else "window.assistant .sidebar > label.highlight"} {{ color: {p['selectionText']}; background-color: {p['selection']}; }}
popover.emoji-picker {".emoji :hover" if version == 3 else "emoji:focus, popover.emoji-picker emoji:hover, emoji-completion-row:focus, emoji-completion-row:hover"} {{ background: {c['hover']}; }}
"""
    if version == 3:
        after = (" + button", " + entry", " + spinbutton:not(.vertical)", " + combobox > box > button.combo")
        for state, colour in ((":focus", p["focus"]), (":focus.error", c["bad"]), (":focus.warning", c["doubt"]), (":drop(active)", line)):
            fields = [f"{kind}{state}" for kind in ("entry", "spinbutton:not(.vertical)")]
            out += f"{', '.join(f'.linked{OWN}:not(.vertical) > {field}{then}' for field in fields for then in after)} {{ border-left-color: {colour}; }}\n"
            out += f"{', '.join(f'.linked.vertical{OWN} > {field}{then}' for field in fields for then in after)} {{ border-top-color: {colour}; }}\n"
        tag = "border: none; background-image: none;"
        out += f""".entry-tag, :backdrop .entry-tag {{ color: {c['ink']}; background-color: {c['fill']}; {tag} }}
.entry-tag:hover, :not(:backdrop) .entry-tag.button:hover {{ color: {c['ink']}; background-color: {c['hover']}; {tag} }}
:not(:backdrop) .entry-tag.button:active {{ background-color: {c['pressed']}; }}
infobar.info *:link, infobar.question *:link, infobar.warning *:link, infobar.error *:link {{ color: {p['link']}; }}
messagedialog .titlebar {{ background-color: {p['groundWindow']}; background-image: none; }}
* {{ -GtkTextView-error-underline-color: {c['bad']}; -gtk-secondary-caret-color: {line}; }}
"""
    else:
        out += f"""window.dialog.message .titlebar {{ background-color: {p['groundWindow']}; background-image: none; }}
editablelabel > stack > text {{ background-color: {p['groundView']}; border-color: {line}; }}
filechooser gridview child:hover {{ background-color: {c['hover']}; }}
filechooser gridview child:active {{ background-color: {c['pressed']}; }}
filechooser gridview child:selected, filechooser gridview child:selected:hover, filechooser gridview child:selected:active {{ color: {p['selectionText']}; background-color: {p['selection']}; }}
filechooser gridview child:selected:backdrop {{ color: {c['ink']}; background-color: {p['inactiveSelection']}; }}
preedit.spelling-error, entry > text > preedit.spelling-error, spinbutton:not(.vertical) > text > preedit.spelling-error, spinbutton.vertical > text > text > preedit.spelling-error {{ text-decoration-color: {c['bad']}; }}
preedit.compose-error, entry > text > preedit.compose-error, spinbutton:not(.vertical) > text > preedit.compose-error, spinbutton.vertical > text > text > preedit.compose-error {{ text-decoration-color: {c['bad']}; }}
"""
    return out


def menu_boxes(version, state=""):
    """The check boxes and radio buttons of a menu's rows in a state."""
    rows = (f"menu{OWN} menuitem", f".menu{OWN} menuitem", f".context-menu{OWN} menuitem", f"popover{OWN} modelbutton") if version == 3 else (f"popover.menu{OWN} modelbutton",)
    return [(row, f"{node}{state}") for row in rows for node in ("check", "radio")]


def marks_css(version, tokens, p):
    """The marks in the text colour: of a box that is on in a window that is not active, and of a menu, where the chosen row wears the
    check alone, without a box (MenuItem.qml), and in the highlighted row's text colour."""
    def image(name, role):
        if version == 3:
            return mark_image(3, tokens, f"{name}-{role}", None)
        mark = mark_image(4, tokens, name, p[MARK_ROLES[role]])
        return from_theme(f"{name}-{role}", mark) if version == "sheet" else mark

    box = value(tokens["control"]["checkBoxSize"])
    off = value(tokens["material"]["disabledOpacity"])
    boxes = functools.partial(check_boxes, version)

    def listed(found, hover=""):
        return ", ".join(f"{row}{hover} {node}" for row, node in found)

    lit = (":hover",) if version == 3 else (":hover", ":selected")
    size = f" -gtk-icon-size: {box}px;" if version != 3 else " -gtk-icon-shadow: none;"
    return f"""{boxes(':checked:backdrop', ('check',))} {{ -gtk-icon-source: {image('checkmark', 'ink')}; }}
{boxes(':indeterminate:backdrop')} {{ -gtk-icon-source: {image('minus', 'ink')}; }}
{boxes(':checked:backdrop', ('radio',))} {{ -gtk-icon-source: {image('dot', 'ink')}; }}
/* A menu's row: the check alone */
{listed(menu_boxes(version))} {{
  min-width: {box}px; min-height: {box}px; padding: 0; border: none; background: none; box-shadow: none; color: inherit; -gtk-icon-source: none;{size}
}}
{listed(menu_boxes(version, ':checked'))} {{ -gtk-icon-source: {image('checkmark', 'ink')}; }}
{listed(menu_boxes(version, ':indeterminate'))} {{ -gtk-icon-source: {image('minus', 'ink')}; }}
{', '.join(listed(menu_boxes(version, ':checked'), hover) for hover in lit)} {{ -gtk-icon-source: {image('checkmark', 'menu')}; }}
{', '.join(listed(menu_boxes(version, ':indeterminate'), hover) for hover in lit)} {{ -gtk-icon-source: {image('minus', 'menu')}; }}
{listed(menu_boxes(version, ':disabled'))} {{ {f'opacity: {off};' if version == 3 else f'filter: opacity({off});'} }}
"""


def theme_controls_css(version, tokens, p, over, hc):
    """controls_css for a theme, then what the line and what is off look like on a selected row and over a picture (`over`: the dark
    appearance's palette)."""
    c, o = control_colours(tokens, p, hc), control_colours(tokens, over, hc)
    out = controls_css(version, tokens, c, lambda name: mark_image(3, tokens, name, c["mark"]) if version == 3 else f"var(--grassfield-{name})")
    # GTK 3's line has its colour before the rules of a window that is not active, which take it back.
    out = line_css([("", c["line"], None)]) + out + marks_css(version, tokens, p) + lines_elsewhere_css(tokens, p, over, hc)
    on = {state: ", ".join(check_boxes(version, f":{state}:backdrop", (node,), OSD + " ", False) for node in nodes)
          for state, nodes in (("checked", ("check",)), ("indeterminate", ("check", "radio")))}
    mark = (lambda name: mark_image(3, tokens, name, None)) if version == 3 else (lambda name: f"var(--grassfield-{name})")
    out += (f"{on['checked']} {{ -gtk-icon-source: {mark('checkmark')}; }}\n{on['indeterminate']} {{ -gtk-icon-source: {mark('minus')}; }}\n"
            f"{check_boxes(version, ':checked:backdrop', ('radio',), OSD + ' ', False)} {{ -gtk-icon-source: {mark('dot')}; }}\n")
    row, line, edge = ROW, p["selectionText"], value(tokens["control"]["borderWidth"])
    if version != 3:
        out += f"{KNOB_FOCUS} {{ outline-color: {p['focusRing']}; }}\n"
    return out + over_css(version, tokens, over, hc) + f""".dim-label {{ opacity: {1 if hc else value(tokens['opacity']['o70'])}; }}
{row} switch{OWN}:checked, {OSD} switch{OWN}:checked {{ box-shadow: inset 0 0 0 {edge}px {line}; }}
{check_boxes(version, ':checked', where=f'{row} ', in_cells=False)}, {', '.join(f'treeview{OWN} {n}:selected' for n in ('check', 'radio')) if version == 3 else cells(':selected:not(:backdrop)')} {{ border-color: {line}; }}
{OSD} switch{OWN}:not(:checked) {{ background-color: {o['offTrack']}; box-shadow: inset 0 0 0 {edge}px {o['offEdge']}; }}
{check_boxes(version, ':not(:checked):not(:indeterminate)', where=f'{OSD} ', in_cells=False)} {{ background-color: {o['offFill']}; border-color: {o['offEdge']}; }}
{OSD} scrollbar{OWN} slider {{ background-color: {o['thumb']}; }}
{OSD} scrollbar{OWN} slider:active {{ background-color: {o['thumbPressed']}; }}
"""


def gtk3_grounds(p):
    """The vegetal grounds of GTK 3's Adwaita (not in the -hc themes): window, views and lists, menus and popovers, header bars."""
    gw, gv, gt, ink = p["groundWindow"], p["groundView"], p["groundTitlebar"], p["ink"]
    return f"""
/* Grounds: the vegetal grounds (cahier des charges R-5.5.2) */
@define-color theme_bg_color {gw};
@define-color theme_base_color {gv};
@define-color theme_fg_color {ink};
@define-color theme_text_color {ink};
.background, window.background {{ color: {ink}; background-color: {gw}; }}
.background:backdrop, window.background:backdrop {{ background-color: {gw}; }}
.view, iconview, .view text, iconview text, textview text, treeview.view, list {{ color: {ink}; background-color: {gv}; }}
.view:backdrop, iconview:backdrop, .view text:backdrop, iconview text:backdrop, textview text:backdrop, treeview.view:backdrop,
list:backdrop {{ background-color: {gv}; }}
popover.background, menu, .menu, .context-menu {{ background-color: {p["groundCard"]}; }}
popover.background:backdrop, menu:backdrop, .menu:backdrop, .context-menu:backdrop {{ background-color: {p["groundCard"]}; }}
stacksidebar list, .sidebar, .sidebar:backdrop, placessidebar list {{ background-color: {p["groundSidebar"]}; }}
headerbar, .titlebar:not(headerbar), headerbar:backdrop, .titlebar:not(headerbar):backdrop {{
  background-color: {gt};
  background-image: none;
}}
"""


# --- what GTK says more precisely ---------------------------------------------------------------------------------------------

# GTK's sheets hold their blue as literal colours, in hundreds of selectors. Where one is more precise than the general rules below of
# gtk3_css and gtk4_css, it wins over them and the blue stays: the selected row of the list that has the keyboard, the selected text of
# a text view, a selected row under the pointer (visual audit of January 2027, VQ-041). Those selectors are said again here as GTK
# writes them, by what they draw; `tests/integration/gtk_blue.py` reads the installed GTK's own sheets and refuses one left out.
_CHECKS = ("", ":hover", ":active", ":checked", ":checked:hover", ":checked:active")
_DRAGGED = tuple(f"{button}{state}" for button in ("button.dnd", "header.button.dnd") for state in ("", ":active", ":hover", ":selected"))
_TILE_CHECKS = {3: (*(f".content-view:not(list) check{s}" for s in _CHECKS), *(f".view.content-view.check{s}:not(list)" for s in _CHECKS),
                    *(f"iconview.content-view.check{s}:not(list)" for s in _CHECKS)),
                4: (*(f".content-view .tile check{s}:not(list)" for s in _CHECKS), *(f".view.content-view.check{s}:not(list)" for s in _CHECKS),
                    *(f"iconview.content-view.check{s}:not(list)" for s in _CHECKS))}
_ROW_MARKS = ("button", "check", "radio", "switch")
# GTK 3: fields and buttons side by side share an edge, which the one on the right or below draws in the focus colour of its neighbour.
_BOX = ("combobox > box > button.combo", "button", "entry", "spinbutton:not(.vertical)")
LINKED_SIDES = {
    "left": ", ".join(f".linked:not(.vertical) > {a} + {b}" for a in ("entry:focus", "spinbutton:focus:not(.vertical)") for b in _BOX),
    "top": ", ".join((*(f".linked.vertical > {a} + {b}" for a in ("entry:focus:not(:only-child)", "spinbutton:focus:not(:only-child):not(.vertical)")
                        for b in _BOX), *(f".linked.vertical > {a} + {b}" for a in ("entry", "spinbutton:not(.vertical)")
                        for b in ("entry:focus:not(:only-child)", "spinbutton:focus:not(:only-child):not(.vertical)")))),
}
PRECISE = {
    3: {
        "row": ("treeview.view:selected:focus", "iconview:selected:focus", "flowbox flowboxchild:selected", "row.activatable:selected",
                "row.activatable:selected.has-open-popup", "modelbutton.flat:selected", ".menuitem.button.flat:selected",
                ".gtkstyle-fallback:selected", ".content-view .tile:selected", ".content-view .tile:active"),
        "rowHover": ("row.activatable:selected:hover",),
        "fill": (*(f"treeview.view {d}" for d in _DRAGGED), *_TILE_CHECKS[3], ".entry-tag", ":backdrop .entry-tag",
                 "treeview.view.trough:selected", "treeview.view.trough:selected:focus"),
        "fillHover": (".entry-tag:hover", ":not(:backdrop) .entry-tag.button:hover", ":not(:backdrop) .entry-tag.button:active"),
        "image": ("paned > separator:selected", *(f".osd button.suggested-action{s}" for s in
                  ("", ":hover", ":active", ":active:backdrop", ":backdrop", ":checked", ":checked:backdrop")),
                  *(f"button.suggested-action{s}" for s in (":backdrop:active", ":backdrop:checked", ":backdrop:disabled:active",
                    ":backdrop:disabled:checked", ":disabled:active", ":disabled:checked", ".flat:backdrop:active", ".flat:backdrop:checked",
                    ".flat:backdrop:disabled:active", ".flat:backdrop:disabled:checked"))),
        "ink": ("button.suggested-action.flat", "button.suggested-action.flat:backdrop", "button.suggested-action.flat:disabled",
                "button.suggested-action.flat:backdrop:disabled"),
        "text": (".view text selection:focus", ".view text:selected:focus", "textview text selection:focus", "textview text:selected:focus",
                 "iconview text selection", "iconview text selection:focus", "spinbutton:not(.vertical) selection",
                 "treeview.view acceleditor > label", "popover.emoji-picker .emoji :hover"),
        "disabled": (*(f"{w}{b}:disabled:selected" for w in (".view", "calendar", "flowbox flowboxchild", "iconview", "modelbutton.flat",
                       ".menuitem.button.flat", "row", ".view text", "textview text") for b in ("", ":backdrop")),
                     *(f"{w} selection{b}:disabled" for w in (".view text", "textview text", "iconview text", "entry", "spinbutton:not(.vertical)")
                       for b in ("", ":backdrop")), "textview text selection:disabled:focus", "iconview text selection:disabled:focus",
                     "textview text:disabled:selected:focus", "iconview:disabled:selected:focus", "label:disabled selection",
                     "label:disabled:selected", "label:backdrop selection:disabled", "label:backdrop:disabled:selected",
                     "treeview.view:disabled:selected", "treeview.view:disabled:selected:backdrop"),
        "onRow": ("treeview.view.expander:selected", "*:selected *:link", "*:selected *:link:active", "*:selected *:link:visited",
                  "*:link:selected", *(f"*:selected button{s}" for s in (":link", ":visited", ":active:link", ":active:visited")),
                  *(f"*:selected button{s}" for s in (":link > label", ":link > label:active", ":link > label:visited", ":visited > label",
                    ":visited > label:active", ":visited > label:visited")), "button:selected:link", "button:selected:visited",
                  "button:link > label:selected", "button:visited > label:selected"),
        "offRow": ("treeview.view.expander:selected:backdrop",),
        "edge": (*(f"row:selected {m}" for m in _ROW_MARKS), "row:selected switch:backdrop", "row:selected switch > slider",
                 "row:selected switch > slider:checked", "switch:checked > slider", "switch:backdrop:checked > slider",
                 *(f"row:selected {m}" for m in ("progressbar progress", "progressbar trough", "scale fill", "scale highlight", "scale slider",
                   "scale slider:disabled", "scale trough")), "progressbar row:selected progress", "progressbar row:selected trough",
                 "scale row:selected fill", "scale row:selected highlight", "scale row:selected trough",
                 *(f"treeview.view {m}:selected{f}" for m in ("check", "radio") for f in ("", ":focus"))),
        "band": ("rubberband", ".rubberband", "flowbox rubberband", "treeview.view rubberband", ".content-view rubberband",
                 ".content-view .rubberband"),
        "line": ("levelbar block.high", "levelbar block:not(.empty)", "levelbar block.high:backdrop", "levelbar block:not(.empty):backdrop",
                 "treeview.view.progressbar", "scrollbar slider:hover:active"),
        "lineEdge": ("scale slider:active", "spinbutton:not(.vertical) progress", "treeview.view:drop(active)", "button.emoji-section:checked"),
        "lineInk": ("entry image:active", "spinbutton:not(.vertical) image:active", "scrollbar button:active", "scrollbar button:checked",
                    "placessidebar row.sidebar-new-bookmark-row"),
        "cell": tuple(f"treeview.view.progressbar:selected{s}" for s in ("", ":focus", ":backdrop", ":focus:backdrop")),
        "focus": ("treeview entry:focus", "treeview entry.flat:focus", ".osd entry:focus", ".osd spinbutton:focus:not(.vertical)"),
        "bar": (".menubar > menuitem:hover", "menubar > menuitem:hover"),
    },
    4: {
        "row": ("treeview.view:selected", "treeview.view:selected:focus", "columnview.view:selected", "columnview.view:selected:focus",
                "iconview:selected:focus", "row.activatable:selected", "row.activatable:selected.has-open-popup", "modelbutton.flat:selected",
                "filechooser gridview child:selected", "emoji-completion-row:focus", "emoji-completion-row:hover",
                ".content-view .tile:selected", ".content-view .tile:active"),
        "rowHover": ("row.activatable:selected:hover", "filechooser gridview child:selected:hover", "filechooser gridview child:selected:active"),
        "fill": (*(f"{view} {d}" for view in ("treeview.view", "columnview.view") for d in _DRAGGED), *_TILE_CHECKS[4],
                 *(f"{view}.trough:selected{s}" for view in ("treeview.view", "columnview.view") for s in ("", ":focus"))),
        "image": ("paned > separator:selected", *(f".osd button.suggested-action{s}" for s in
                  ("", ":hover", ":active", ":active:backdrop", ":checked", ":checked:backdrop")), "button.suggested-action:disabled:active",
                  "button.suggested-action:disabled:checked", "list > row button.image-button:not(.flat).suggested-action",
                  "popover.menu box.circular-buttons button.suggested-action.circular.image-button.model"),
        "text": ("textview > text:selected:focus", "treeview.view acceleditor > label", "columnview.view acceleditor > label",
                 "spinbutton.vertical > text > selection:focus-within", "popover.emoji-picker emoji:focus", "popover.emoji-picker emoji:hover",
                 "columnview row:not(:selected) cell editablelabel.editing text selection:focus-within"),
        "disabled": (*(f"{w}:disabled:selected" for w in (".view", "calendar > grid > label.day-number", "flowbox > flowboxchild",
                       "gridview > child", "iconview", "modelbutton.flat", "row", "label", "textview > text", "treeview.view", "columnview.view")),
                     "textview > text:disabled:selected:focus", "iconview:disabled:selected:focus", "label:disabled > selection",
                     "treeview.view:disabled:selected:backdrop", "columnview.view:disabled:selected:backdrop"),
        "onRow": ("treeview.view.expander:selected", "columnview.view.expander:selected", *(f"*:selected {w}{s}" for w in ("link", "button.link")
                  for s in ("", ":active", ":visited")), "link:selected", "button.link:selected"),
        "edge": (*(f"row:selected {m}" for m in _ROW_MARKS), *(f"row:selected {m}" for m in ("progressbar > trough",
                 "progressbar > trough > progress", "scale > trough", "scale > trough > fill", "scale > trough > highlight",
                 "scale > trough > slider", "scale > trough > slider:disabled")),
                 *(f"treeview.view {m}:selected{f}" for m in ("check", "radio") for f in ("", ":focus"))),
        "band": ("rubberband", *(f"{w} > rubberband" for w in (".content-view", "flowbox", "gridview", "treeview.view", "columnview.view"))),
        "line": ("levelbar > trough > block.high", "levelbar > trough > block:not(.empty)", "treeview.view.progressbar",
                 "columnview.view.progressbar", "scrollbar > range > trough > slider:hover:active"),
        "lineEdge": ("scale > trough > slider:active", "spinbutton:not(.vertical) > progress > trough > progress",
                     "spinbutton.vertical > text > progress > trough > progress", *(f"{w} > dndtarget:drop(active)" for w in
                     ("treeview.view", "columnview.view", "iconview")), "button.emoji-section:checked"),
        "lineInk": ("entry > image:active", "spinbutton:not(.vertical) > image:active", "spinbutton.vertical > text > image:active",
                    "placessidebar .navigation-sidebar > row.sidebar-new-bookmark-row"),
        "cell": tuple(f"{w}.progressbar:selected{s}" for w in ("treeview.view", "columnview.view")
                      for s in ("", ":focus", ":backdrop", ":focus:backdrop")),
        "focus": ("treeview entry:focus-within", "treeview entry.flat:focus-within", ".osd entry:focus-within",
                  ".osd spinbutton.vertical > text:focus-within", ".osd spinbutton:focus-within:not(.vertical)"),
        "bar": ("menubar > item:selected",),
    },
}


def precise_css(version, p):
    """The rules of PRECISE in the theme's colours. A selected row of a window that is not active comes last, in inactiveSelection. All of
    it comes right after GTK's sheet: the shapes of the controls follow, and win where they are as precise."""
    roles = PRECISE[version]
    s, st, sb, line = p["selection"], p["selectionText"], p["selection"], p["accentLine"]  # a filled control has no edge of its own
    linked = "".join(f"{LINKED_SIDES[side]} {{ border-{side}-color: {p['focus']}; }}\n" for side in LINKED_SIDES) if version == 3 else ""
    hover = f"{', '.join(roles['fillHover'])} {{ background-color: {p['selectionHover']}; border-color: {sb}; }}\n" if "fillHover" in roles else ""
    ink = f"{', '.join(roles['ink'])} {{ color: {p['accentInk']}; background-image: none; border-color: transparent; }}\n" if "ink" in roles else ""
    away = (*(f"{selector}:backdrop" for selector in roles["row"] + roles["rowHover"]), *roles.get("offRow", ()))
    return f"""
/* Where GTK's own selector is the more precise (gen-gtk-themes.py PRECISE) */
{", ".join(roles["row"])} {{ background-color: {s}; color: {st}; }}
{", ".join(roles["rowHover"])} {{ background-color: {p["selectionHover"]}; color: {st}; }}
{", ".join(roles["fill"])} {{ background-color: {s}; }}
{hover}{", ".join(roles["image"])} {{ background-color: {s}; background-image: image({s}); border-color: {sb}; color: {st}; }}
{ink}{", ".join(roles["text"])} {{ background-color: {p["highlight"]}; color: {p["highlightText"]}; }}
{", ".join(roles["disabled"])} {{ color: {p["selectionDisabled"]}; }}
{", ".join(roles["onRow"])} {{ color: {st}; }}
{", ".join(roles["edge"])} {{ border-color: {sb}; }}
{", ".join(roles["band"])} {{ border: 1px solid {line}; background-color: {p["band"]}; }}
{", ".join(roles["line"])} {{ background-color: {line}; background-image: none; border-color: {line}; }}
{", ".join(roles["lineEdge"])} {{ border-color: {line}; }}
{", ".join(roles["lineInk"])} {{ color: {line}; }}
{", ".join(roles["cell"])} {{ color: {s}; background-color: {st}; background-image: none; }}
{", ".join(roles["focus"])} {{ border-color: {p["focus"]}; box-shadow: none; }}
{", ".join(roles["bar"])} {{ color: {p["ink"]}; box-shadow: none; }}
* {{ -gtk-secondary-caret-color: {line}; }}
{linked}{", ".join(away)} {{ background-color: {p["inactiveSelection"]}; color: {p["ink"]}; }}
"""


def gtk3_css(name, dark, hc, p, tokens):
    line, s, st, link = p["accentLine"], p["selection"], p["selectionText"], p["link"]
    hl, hlt = p["highlight"], p["highlightText"]
    # Increase Contrast keeps the Grassfield grounds (UI audit of 2026-12-12, A2: the -hc themes fell back to HighContrast's greys,
    # while the Grassfield apps keep their grounds and strengthen their edges) and, since 2027-01-02, the widgets too.
    c = surface_colours(tokens, p, hc)
    plain = (gtk3_grounds(p) + widgets_css(3, tokens, p, c) + surfaces_css(3, tokens, c) + leftovers_css(3, tokens, p, c)
             + theme_controls_css(3, tokens, p, palette(tokens, name, True), hc))
    # A window that is not active selects in the inactive selection colour (R-4.1.8), with Increase Contrast too, as the apps do.
    inactive, inactive_text = p["inactiveSelection"], p["ink"]
    return header(name, dark, hc, 3) + f"""@import url("{GTK3_IMPORT[dark, hc]}");
{precise_css(3, p)}{plain}{capsule_css(3, hc, p, tokens)}
@define-color theme_selected_bg_color {s};
@define-color theme_selected_fg_color {st};
@define-color theme_unfocused_selected_bg_color {inactive};
@define-color theme_unfocused_selected_fg_color {inactive_text};
@define-color placeholder_text_color {p["placeholder"]};

/* A window that is not active: its text stays as it is, its title bar and its accent say it (R-4.1.8) */
.background:backdrop, .view:backdrop, iconview:backdrop, .view text:backdrop, textview text:backdrop, list:backdrop, placessidebar row:backdrop,
treeview.view:backdrop, .inline-toolbar toolbutton > button:backdrop {{ color: {p["ink"]}; }}

/* Selected rows and cells */
*:selected, *:selected:focus, .view:selected, .view:selected:focus, iconview:selected, treeview.view:selected, treeview.view:selected:focus, row:selected, row.activatable:selected:hover, row.activatable:selected.has-open-popup,
flowboxchild:selected, calendar:selected {{
  background-color: {s};
  color: {st};
}}
*:selected:backdrop, .view:selected:backdrop, row:selected:backdrop, row.activatable:selected:backdrop, treeview.view:selected:backdrop,
iconview:selected:backdrop, flowboxchild:selected:backdrop {{
  background-color: {inactive};
  color: {inactive_text};
}}

/* Selected text */
.view text:selected, textview text:selected, selection, selection:focus, selection:backdrop, .view text selection,
textview text selection, entry selection, label selection, spinbutton selection {{
  background-color: {hl};
  color: {hlt};
}}

/* Checked boxes, radios and switches */
check:checked, check:indeterminate, radio:checked, radio:indeterminate,
check:checked:hover, check:indeterminate:hover, radio:checked:hover, radio:indeterminate:hover,
check:checked:active, check:indeterminate:active, radio:checked:active, radio:indeterminate:active,
check:checked:backdrop, check:indeterminate:backdrop, radio:checked:backdrop, radio:indeterminate:backdrop {{
  color: {st};
  background-color: {s};
  background-image: none;
  border-color: {s};
}}
switch:checked, switch:checked:hover, switch:checked:backdrop {{
  color: {st};
  background-color: {s};
  background-image: none;
  border-color: {s};
}}
switch:checked slider, switch:checked:hover slider, switch:checked:backdrop slider {{ border-color: {s}; }}

/* Progress bars, sliders and level bars */
progressbar progress, progressbar progress:backdrop, scale highlight, scale highlight:backdrop, scale fill,
levelbar block.filled {{
  background-color: {line};
  background-image: none;
  border-color: {line};
}}
/* A field's progress is the line under its text */
entry progress, spinbutton:not(.vertical) progress {{ border-color: {line}; }}

/* Focused fields */
entry:focus, spinbutton:not(.vertical):focus, spinbutton.vertical entry:focus, combobox entry:focus {{
  border-color: {p["focus"]};
  box-shadow: none;
}}
{focus_css(3, p)}
/* Menu items under the pointer (docs/design-system.md section 12.6) */
menu menuitem:hover, .menu menuitem:hover, .context-menu menuitem:hover {{
  color: {hlt};
  background-color: {hl};
}}

/* Links: one blue in every accent (link buttons colour their label) */
*:link, button:link, button:link > label, *:link:hover, button:hover:link, button:link > label:hover, *:link:active,
button:active:link, button:link > label:active, *:link:backdrop, button:backdrop:link, button:link > label:backdrop,
*:link:backdrop:backdrop:hover, *:link:backdrop:backdrop:hover:selected {{
  color: {link};
}}
*:link:visited, button:visited, button:visited > label, button:link > label:visited, button:visited > label:visited,
button:active:visited, button:backdrop:visited, button:hover:visited, button:visited > label:active, button:visited > label:backdrop,
button:visited > label:hover {{
  color: {link};
}}
"""


# A popover of GTK 4 but the two it lays over a touched text, which stay dark and see-through.
POPOVER = "popover.background:not(.touch-selection):not(.magnifier) > {}"


def gtk4_grounds(p):
    """The vegetal grounds of GTK 4's Default (not in the -hc themes): window, views and lists, popovers, header bars."""
    gw, gv, gt, ink = p["groundWindow"], p["groundView"], p["groundTitlebar"], p["ink"]
    menus = POPOVER.format
    return f"""
/* Grounds: the vegetal grounds (cahier des charges R-5.5.2) */
@define-color window_bg_color {gw};
@define-color window_fg_color {ink};
@define-color view_bg_color {gv};
@define-color view_fg_color {ink};
@define-color headerbar_bg_color {gt};
@define-color popover_bg_color {p["groundCard"]};
@define-color card_bg_color {p["groundCard"]};
window.background, .background {{ color: {ink}; background-color: {gw}; }}
.view, textview > text, iconview, listview, columnview, gridview, list, treeview.view {{ color: {ink}; background-color: {gv}; }}
listview:backdrop, list:backdrop {{ background-color: {gv}; }}
.sidebar list:backdrop, .sidebar listview.view:backdrop {{ background-color: transparent; }}
popover > contents, popover > arrow, {menus("contents")}, {menus("arrow")}, popover.menu > arrow {{ background-color: {p["groundCard"]}; }}
headerbar, headerbar:backdrop, .titlebar:not(headerbar), .titlebar:backdrop:not(headerbar) {{ background-color: {gt}; background-image: none; }}
.navigation-sidebar, .navigation-sidebar:backdrop, stacksidebar, stacksidebar > scrolledwindow > viewport > list, stacksidebar > scrolledwindow > viewport > list:backdrop, .sidebar {{ background-color: {p["groundSidebar"]}; }}
"""


def gtk4_css(name, dark, hc, p, tokens):
    line, s, st, link = p["accentLine"], p["selection"], p["selectionText"], p["link"]
    hl, hlt = p["highlight"], p["highlightText"]
    # Increase Contrast keeps the grounds (A2), and a window that is not active selects in inactiveSelection (R-4.1.8; UI audit of
    # 2026-12-12, A3: GTK 4 kept the accent in a window in the background, GTK 3, Qt and the Grassfield apps did not).
    over = palette(tokens, name, True)
    c = surface_colours(tokens, p, hc)
    plain = (gtk4_grounds(p) + sheet_hints_css(tokens, p, hc) + widgets_css(4, tokens, p, c) + surfaces_css(4, tokens, c) + leftovers_css(4, tokens, p, c)
             + theme_controls_css(4, tokens, p, over, hc))
    inactive, inactive_text = p["inactiveSelection"], p["ink"]
    return header(name, dark, hc, 4) + f"""@import url("{GTK4_IMPORT[dark, hc]}");
{precise_css(4, p)}{plain}{capsule_css(4, hc, p, tokens)}
@define-color theme_selected_bg_color {s};
@define-color theme_selected_fg_color {st};
@define-color theme_unfocused_selected_bg_color {inactive};
@define-color theme_unfocused_selected_fg_color {inactive_text};

/* A window that is not active: its selection in inactiveSelection (R-4.1.8) */
window:backdrop *:selected, window:backdrop row:selected, window:backdrop .view:selected, window:backdrop iconview:selected,
window:backdrop gridview > child:selected, window:backdrop listview > row:selected, window:backdrop listview:not(:focus-within) > row:selected,
window:backdrop columnview > listview > row:selected, window:backdrop treeview.view:selected, window:backdrop columnview.view:selected,
window:backdrop row.activatable:selected:hover, window:backdrop flowbox > flowboxchild:selected {{
  background-color: {inactive};
  color: {inactive_text};
}}

/* Selected rows and cells */
*:selected, row:selected, .view:selected, .view:selected:focus, textview > text:selected, iconview:selected,
gridview > child:selected, listview > row:selected, listview:not(:focus-within) > row:selected, columnview > listview > row:selected, flowbox > flowboxchild:selected,
treeview.view:selected, treeview.view:selected:focus, columnview.view:selected, columnview.view:selected:focus,
row.activatable:selected:hover, row.activatable:selected.has-open-popup, calendar > grid > label.day-number:selected {{
  background-color: {s};
  color: {st};
}}
calendar > grid > label.day-number:checked {{ background-color: {s}; color: {st}; }}

/* Selected text */
selection, text > selection, text > selection:focus-within, label > selection, label > selection:focus-within,
entry > text > selection:focus-within, textview > text > selection:focus-within, editablelabel > stack > text > selection:focus-within,
spinbutton:not(.vertical) > text > selection:focus-within, spinbutton.vertical > text > text > selection:focus-within {{
  background-color: {hl};
  color: {hlt};
}}

/* Checked boxes, radios and switches */
check:checked, check:indeterminate, radio:checked, radio:indeterminate,
check:checked:hover, check:indeterminate:hover, radio:checked:hover, radio:indeterminate:hover,
check:checked:active, check:indeterminate:active, radio:checked:active, radio:indeterminate:active {{
  color: {st};
  background-color: {s};
  background-image: none;
  border-color: {s};
}}
switch:checked, switch:checked:hover {{
  color: {st};
  background-color: {s};
  background-image: none;
  border-color: {s};
}}
switch:checked > slider, row:selected switch > slider, row:selected switch > slider:checked {{ border-color: {s}; }}

/* Progress bars, sliders and level bars */
progressbar > trough > progress, scale > trough > highlight, scale > trough > fill, levelbar > trough > block.filled,
entry > progress > trough > progress {{
  background-color: {line};
  background-image: none;
  border-color: {line};
}}
{focus_css(4, p)}
/* Menu items under the pointer (docs/design-system.md section 12.6) */
popover.menu modelbutton:hover, popover.menu modelbutton:selected {{ color: {hlt}; background-color: {hl}; }}

/* Links: one blue in every accent */
link, button.link, link:hover, button.link:hover, link:active, button.link:active {{ color: {link}; }}
link:visited, button.link:visited {{ color: {link}; }}
"""


def variant_css(version, name, dark, hc, filename, target):
    """A variant file: the gtk.css of the theme of the same accent whose name says what GTK asks for."""
    return (f"/* GENERATED by ui/tools/gen-gtk-themes.py (ADR-0035 D-8). Do not edit.\n"
            f"   {theme_name(name, dark, hc)}/gtk-{version}.0/{filename}: what GTK {version} loads for this variant. */\n"
            f'@import url("../../{target}/gtk-{version}.0/gtk.css");\n')


# --- the libadwaita sheet (owner decision Q-26) ------------------------------------------------------------------------------

# Where libadwaita 1.10 gives --accent-bg-color a value of its own: white over a picture or a video, red, orange and green for what
# failed, warns or succeeded. The line is that value there.
OWN_FILLS = (".osd:not(progressbar)", ".osd popover > contents", ".app-notification", "popover.touch-selection > contents",
             "popover.magnifier > contents", ".error", ".warning", ".success")
# What it draws a thin mark in, from that variable. None is one of the above: its two variables would each be made from the other.
LINE_MARKS = (*(f"{mark}:not(.error):not(.warning):not(.success)" for mark in ("progressbar", "scale:not(.osd)", "levelbar:not(.osd)")),
              "entry > progress", "spinbutton > progress", "notebook > header > tabs > tab")
# Where libadwaita draws the focus of one widget on another (FOCUSED is the focused one), and the thin marks it makes from the accent's
# text colour: both at half its strength, which the accent's ink does not have to spare (2.6:1 in the dark appearance).
FOCUS_ELSEWHERE = (*(f"row.{kind}.focused:not(.error):not(.warning):not(.success)" for kind in ("entry", "spin")),
                   "expander-widget:focus:focus-visible > box > title", "notebook:focus:focus-visible > header > tabs > tab:checked",
                   KNOB_FOCUS, "tabbar tabbox > tabboxchild:focus-within:focus-visible",
                   "tabgrid > tabgridchild:focus:focus-visible .card", "columnview row cell editablelabel:focus-within",
                   "calendar > grid > label:focus")
SOFT_MARKS = ("tabbar tabbox > revealer > indicator", "tabbar tab indicator", "dnd tab indicator")


def libadwaita_colours(p):
    """libadwaita's named colours (libadwaita 1.10: its CSS variables are made from them) for one appearance."""
    return {"accent_bg_color": p["selection"], "accent_fg_color": p["selectionText"], "accent_color": p["accentInk"],
            **status_colours(p),
            "window_bg_color": p["groundWindow"], "window_fg_color": p["ink"],
            "view_bg_color": p["groundView"], "view_fg_color": p["ink"],
            "headerbar_bg_color": p["groundTitlebar"], "headerbar_fg_color": p["ink"], "headerbar_backdrop_color": p["groundTitlebar"],
            "headerbar_border_color": p["ink"],
            "sidebar_bg_color": p["groundSidebar"], "sidebar_fg_color": p["ink"], "sidebar_backdrop_color": p["groundSidebar"],
            "secondary_sidebar_bg_color": p["groundCard"], "secondary_sidebar_fg_color": p["ink"],
            "card_bg_color": p["groundCard"], "card_fg_color": p["ink"],
            "popover_bg_color": p["groundCard"], "popover_fg_color": p["ink"],
            "dialog_bg_color": p["groundWindow"], "dialog_fg_color": p["ink"],
            "thumbnail_bg_color": p["groundView"], "thumbnail_fg_color": p["ink"],
            "grassfield_accent_line": p["accentLine"],
            "grassfield_knob_off_edge": p["knobOffEdge"] or "transparent", "grassfield_knob_on_edge": p["knobOnEdge"] or "transparent"}


def sheet_knob(tokens, p):
    """The edges of a switch's knob in the sheet, for both contrasts (control_colours)."""
    edge = with_alpha(value(tokens["color"]["light"]["materialBorder"]), value(tokens["control"]["offEdgeOpacity"]))
    return {"knobOffEdge": None if p["dark"] else edge, "knobOnEdge": p["selectionText"] if knob_outlined(tokens, p["knob"], p["selection"]) else None}


def sheet_controls_css(tokens, light, dark):
    """controls_css for the libadwaita sheet, whose marks come in the accent's text colour of each appearance; over a picture, where
    libadwaita's fill is white, in the light appearance's text colour. Its variables are how strong the edge of what is off, the line's
    track, the tooltip's edge and the scroll bar are, each with its Increase Contrast value, which adds the edge of what is on."""
    control, material, track = tokens["control"], tokens["material"], tokens["horizon"]["trackOpacity"]
    def image(colour):
        return lambda name: f"var(--grassfield-{name}, {mark_image(4, tokens, name, colour)})"

    def marks(colour, where="", also=""):
        nodes = (("check", ":checked", "checkmark"), ("check", ":indeterminate", "minus"), ("radio", ":indeterminate", "minus"), ("radio", ":checked", "dot"))
        return "".join(f"{check_boxes('sheet', state + also, (node,), where)} {{ -gtk-icon-source: {image(colour)(name)}; }}\n"
                       for node, state, name in nodes)

    def levels(name, thumb):
        return (f"--grassfield-off-edge: {percent(control['offEdgeOpacity'][name])}; --grassfield-track: {percent(track[name])}; "
                f"--grassfield-edge: {percent(material['borderOpacity'][name])}; --grassfield-thumb: {percent(value(control[thumb]))};")

    more = "--grassfield-on-more: color-mix(in srgb, @window_fg_color var(--grassfield-edge), transparent);"
    # libadwaita draws every line in the text colour at this strength: the separators'.
    lines = lambda name, which: f":root {{ --border-opacity: {percent(material[name][which])}; }}"  # noqa: E731
    o = surface_colours(tokens, dark)
    return (f":root {{ {levels('value', 'scrollbarThumbOpacity')} }}\n"
            f"{lines('separatorOpacityLight', 'value')}\n@media (prefers-color-scheme: dark) {{ {lines('separatorOpacity', 'value')} }}\n"
            f"@media (prefers-contrast: more) {{ :root {{ {levels('increaseContrast', 'scrollbarPressedOpacity')} {more} }} {lines('separatorOpacityLight', 'increaseContrast')} }}\n"
            f"@media (prefers-contrast: more) and (prefers-color-scheme: dark) {{ {lines('separatorOpacity', 'increaseContrast')} }}\n"
            f"{controls_css('sheet', tokens, sheet_colours(tokens), image(light['selectionText']))}"
            f"{marks_css('sheet', tokens, light)}"
            f"@media (prefers-color-scheme: dark) {{\n{marks(dark['selectionText'])}{marks_css('sheet', tokens, dark)}}}\n"
            f"{marks(light['ink'], '.osd ')}{marks(light['ink'], '.osd ', ':backdrop')}"
            f"/* Over a picture the fields and the buttons that this sheet colours take the dark appearance's */\n"
            f".osd entry:not(.flat), .osd spinbutton:not(.flat) {{ color: {o['fieldText']}; background-color: {o['field']}; }}\n"
            f".osd button.destructive-action, .osd menubutton.destructive-action > button {{ color: {o['danger']}; background-color: {o['fill']}; }}\n"
            f".osd button.suggested-action:backdrop {{ color: {o['ink']}; background-color: {o['fill']}; }}\n")


def status_colours(p):
    """What failed, warns, succeeded or destroys, as libadwaita names them: the fill with its text, and the text on the grounds."""
    return {"destructive_bg_color": p["destructive"], "destructive_fg_color": p["destructiveText"], "destructive_color": p["danger"],
            "error_bg_color": p["destructive"], "error_fg_color": p["destructiveText"], "error_color": p["danger"],
            "warning_bg_color": p["warnFill"], "warning_fg_color": p["warnFillText"], "warning_color": p["warnInk"],
            "success_bg_color": p["doneFill"], "success_fg_color": p["doneFillText"], "success_color": p["doneInk"]}


# What is selected in libadwaita and in GTK 4: a row, a cell of a grid, what a tree draws itself.
SELECTED = ("row:selected", "gridview > child:selected", "flowbox > flowboxchild:selected", "iconview:selected", "treeview.view:selected",
            "columnview.view:selected")


def sheet_widgets_css(tokens, p):
    """The widgets of libadwaita and what it draws its own way, for the sheet. Its colours are the sheet's named ones, its own variables
    where libadwaita has one: an application's widgets follow those, and a rule of the sheet outranks the application's own."""
    control, radius, typo, store = tokens["control"], tokens["radius"], tokens["typography"], tokens["store"]
    files, toolbar, spacing = tokens["files"], tokens["toolbar"], tokens["spacing"]
    regular, title, heading = value(typo["menuWeight"]), value(typo["titleWeight"]), value(typo["headingWeight"])
    corner, rows = p["radiusControl"], p["radiusHighlight"]
    line, seg = value(control["borderWidth"]), value(control["segmentPillInset"])
    soft = f"0 {value(control['knobShadowOffsetY'])}px {value(control['knobShadowBlur'])}px @grassfield_pillShadow"
    alert = value(control["alertButtonHeight"])
    tall, pill = value(files["tabHeight"]), value(files["tabPillInset"])
    strip = (value(files["tabBarHeight"]) - tall) // 2
    high, inset = value(toolbar["groupButton"]), value(toolbar["buttonInset"])
    row = value(tokens["sidebar"]["rowHeight"])
    active = ", ".join(s + ":not(:backdrop)" for s in SELECTED)
    behind = ", ".join("window:backdrop " + s for s in SELECTED)
    on = "@grassfield_onText"
    # A button that is not flat, on a row filled with the accent: on the window's ground, as in the themes, or its text falls to 4.0:1 and
    # the red one's to 1.8:1.
    on_row = f"row{OWN}:selected:not(:backdrop) button:not(.flat):not(.suggested-action):not(.link):not(.osd):not(.sidebar-button)"
    menus = ("popover.menu list > row", "popover.menu listview > row")
    # The rule above would round every corner of what is joined to its neighbour: these are square again.
    joined = ("button", "entry", "spinbutton", "menubutton > button", "dropdown > button", "combobox > box > button", "fontbutton > button", "colorbutton > button")

    def square(first, last, *corners):
        sides = [f".linked:not(.vertical) > {kind.replace(' >', f'{first} >', 1) if ' >' in kind else kind + first}" for kind in joined]
        return ", ".join([*sides, *last]) + " { " + " ".join(f"border-{c}-radius: 0;" for c in corners) + " }"

    squares = "\n".join((
        square(":not(:first-child):dir(ltr)", ["splitbutton > menubutton > button:dir(ltr):not(.pill):not(.circular)"], "top-left", "bottom-left"),
        square(":not(:last-child):dir(ltr)", ["splitbutton > button:dir(ltr):not(.pill):not(.circular)"], "top-right", "bottom-right"),
        square(":not(:first-child):dir(rtl)", ["splitbutton > menubutton > button:dir(rtl):not(.pill):not(.circular)"], "top-right", "bottom-right"),
        square(":not(:last-child):dir(rtl)", ["splitbutton > button:dir(rtl):not(.pill):not(.circular)"], "top-left", "bottom-left"),
        ".linked.vertical > button:not(:first-child), .linked.vertical > entry:not(:first-child) { border-top-left-radius: 0; border-top-right-radius: 0; }",
        ".linked.vertical > button:not(:last-child), .linked.vertical > entry:not(:last-child) { border-bottom-left-radius: 0; border-bottom-right-radius: 0; }",
        "spinbutton > button:not(.pill):not(.circular) { border-radius: 0; }",
        *(f"spinbutton{kind} > button:not(.pill):not(.circular){place} {{ border-radius: {shape}; }}" for kind, place, shape in
          ((":not(.vertical)", ":dir(ltr):last-child", f"0 {corner}px {corner}px 0"), (":not(.vertical)", ":dir(rtl):last-child", f"{corner}px 0 0 {corner}px"),
           (".vertical", ":first-child", f"{corner}px {corner}px 0 0"), (".vertical", ":last-child", f"0 0 {corner}px {corner}px")))))
    return f"""button:not(.pill):not(.circular), entry, spinbutton, dropdown > button, splitbutton, splitbutton > button, menubutton > button:not(.pill):not(.circular) {{ border-radius: {corner}px; }}
{squares}
/* A field (FieldFrame.qml): its own ground, an edge in the light appearance and with Increase Contrast */
entry:not(.flat), spinbutton:not(.flat) {{ background-color: @grassfield_field; }}
entry.error:not(.flat), spinbutton.error:not(.flat) {{ box-shadow: inset 0 0 0 {FIELD_LINE} @grassfield_bad; }}
entry.warning:not(.flat), spinbutton.warning:not(.flat) {{ box-shadow: inset 0 0 0 {FIELD_LINE} @grassfield_doubt; }}
entry:not(.flat):not(.error):not(.warning):not(.success):not(:drop(active)), spinbutton:not(.flat):not(.error):not(.warning):not(:drop(active)) {{ box-shadow: inset 0 0 0 {FIELD_LINE} @grassfield_fieldEdge; }}
row.spin spinbutton:not(.flat):not(.error):not(.warning):not(:drop(active)) {{ background: none; box-shadow: none; }}
selection, text > selection:focus-within, label > selection {{ color: @grassfield_highlightText; background-color: @grassfield_highlight; }}
/* What is secondary is still read (A2) */
:root {{ --dim-opacity: {percent(value(tokens['opacity']['o70']))}; --disabled-opacity: {percent(value(tokens['material']['disabledOpacity']))}; --active-toggle-bg-color: @grassfield_pill; --active-toggle-fg-color: @window_fg_color; }}
@media (prefers-contrast: more) {{ :root {{ --dim-opacity: 100%; }} }}
/* The weights of the type scale (section 5): a button's label is the menu's, a title the title's */
button, menubutton, splitbutton, toggle-group > toggle, button.font > box > box > label {{ font-weight: {regular}; }}
.title-1, statuspage > scrolledwindow > viewport > box > clamp > box > box > .title {{ font-weight: {heading}; }}
.title-2, .title-3, .title-4, .heading, listview > header, row.button .title, banner .title, sidebar:not(.page).empty statuspage > scrolledwindow > viewport > box > clamp > box > box > .title {{ font-weight: {title}; }}
/* What is selected is filled, in the window that has the keyboard (SidebarRow.qml); what is in it takes its text colour */
{active} {{
  color: {on}; background-color: @grassfield_on; box-shadow: none; --accent-color: {on}; --error-color: {on}; --warning-color: {on}; --success-color: {on};
  --dim-opacity: 100%; --grassfield-line: {on}; --grassfield-on-line: {on}; --grassfield-cell-ink: {on};
}}
row:selected:not(:backdrop) button.suggested-action {{ box-shadow: inset 0 0 0 {line}px {on}; }}
{on_row} {{ color: @grassfield_ink; background-color: @grassfield_ground; background-image: image(@grassfield_fill); }}
{on_row}:hover {{ background-image: image(@grassfield_hover), image(@grassfield_fill); }}
{on_row}:active, {on_row}:checked {{ background-image: image(@grassfield_pressed), image(@grassfield_fill); }}
{on_row}.destructive-action {{ color: @destructive_color; }}
{', '.join(f'{on_row.rsplit(" ", 1)[0]} {kind} > {on_row.rsplit(" ", 1)[1]}' for kind in ("menubutton.flat", "splitbutton.flat", "dropdown.flat", "spinbutton"))} {{ color: inherit; background: none; }}
row:selected:not(:backdrop) popover > contents {{
  --accent-color: @accent_color; --error-color: @error_color; --warning-color: @warning_color; --success-color: @success_color;
  --dim-opacity: {percent(value(tokens['opacity']['o70']))}; --grassfield-line: @grassfield_accent_line; --grassfield-on-line: var(--grassfield-on-more, transparent);
}}
{behind} {{ color: @window_fg_color; background-color: @grassfield_off; }}
sidebar .navigation-sidebar > row > box {{ min-height: {row}px; padding-top: 0; padding-bottom: 0; }}
/* Cards lie flat on the ground, as the groups of Settings */
list.boxed-list, list.content, list.boxed-list-separate > row, .card {{ border-radius: {p['radiusGroup']}px; box-shadow: inset 0 0 0 {line}px @grassfield_edge; }}
/* Menus: the row under the pointer, not the one that is chosen, which has its mark (section 12.6) */
popover > contents {{ border-radius: {p['radiusPopover']}px; }}
popover.menu > contents {{ border-radius: {p['radiusMenu']}px; padding: {p['menuPadding']}px; }}
popover.menu modelbutton, {', '.join(menus)} {{ border-radius: {rows}px; min-height: {p['menuRow']}px; }}
{', '.join(m + ':selected' for m in menus)} {{ color: inherit; background: none; }}
popover.menu modelbutton:hover, popover.menu modelbutton:selected, {', '.join(f'{m}:hover, {m}:selected:hover' for m in menus)} {{ color: @grassfield_highlightText; background-color: @grassfield_highlight; box-shadow: none; }}
/* Something is lost: the label says so, the button is a button (section 12.10) */
button.destructive-action, menubutton.destructive-action > button, splitbutton.destructive-action > button, splitbutton.destructive-action > menubutton > button {{ color: @destructive_color; background-color: @grassfield_fill; }}
button.destructive-action:hover, menubutton.destructive-action > button:hover {{ background-color: @grassfield_fill; background-image: image(@grassfield_hover); }}
button.destructive-action:active, menubutton.destructive-action > button:active {{ background-color: @grassfield_fill; background-image: image(@grassfield_pressed); }}
/* Behind the window that has the keyboard the default button is a button (Button.qml) */
button.suggested-action:backdrop, row.button.suggested-action:backdrop {{ color: @window_fg_color; background-color: @grassfield_fill; }}
/* A choice among a few: a raised pill in a track (SegmentedControl.qml) */
toggle-group {{ ---group-padding: {seg}px; }}
toggle-group:not(.round):not(.flat) {{ border-radius: {corner}px; background-color: @grassfield_fill; }}
toggle-group:not(.round):not(.flat) > toggle {{ border-radius: {corner - seg}px; }}
toggle-group:not(.flat):not(.osd) > toggle:checked {{ box-shadow: inset 0 0 0 {line}px @grassfield_pillEdge, {soft}; }}
/* The views of a window, in its header bar: a group of the toolbar (ToolbarGroup.qml) */
headerbar viewswitcher.wide {{
  min-height: {high}px; margin: {(GTK_BUTTON_HEIGHT - high) // 2}px 0; border-spacing: 0; border-radius: {high // 2}px; background-color: @grassfield_capsule; box-shadow: inset 0 0 0 {line}px @grassfield_rim;
}}
headerbar viewswitcher.wide button.toggle {{ min-height: {high - 2 * inset}px; margin: {inset}px; border-radius: {high // 2 - inset}px; }}
headerbar viewswitcher.wide button.toggle > stack > box.wide {{ padding-top: 0; padding-bottom: 0; }}
headerbar viewswitcher.wide button.toggle:checked {{ background-color: @grassfield_pressed; }}
headerbar toggle-group:not(.flat):not(.osd) {{
  ---group-padding: {inset}px; margin: {(GTK_BUTTON_HEIGHT - high) // 2}px 0; border-radius: {high // 2}px; background-color: @grassfield_capsule; box-shadow: inset 0 0 0 {line}px @grassfield_rim;
}}
headerbar toggle-group:not(.flat):not(.osd) > toggle {{ min-height: {high - 2 * inset}px; padding-top: 0; padding-bottom: 0; border-radius: {high // 2 - inset}px; }}
headerbar toggle-group:not(.flat):not(.osd) > toggle:checked {{ color: inherit; background-color: @grassfield_pressed; box-shadow: none; }}
/* The tabs of a window: a capsule track, the current one a lighter pill (Files' TabBar.qml) */
tabbar tabbox {{ min-height: {tall}px; margin: {strip}px {value(files['tabBarInset'])}px; padding: 0; border-radius: {tall // 2}px; background-color: @grassfield_track; }}
tabbar tabbox > tabboxchild {{ border-radius: {tall // 2}px; }}
tabbar tab, dnd tab {{ min-height: {tall - 2 * pill}px; margin: {pill}px; padding: 0 {spacing['xs']['value']}px; border-radius: {tall // 2 - pill}px; }}
tabbar tab {{ color: @grassfield_tabText; }}
tabbar tab:hover {{ background-color: @grassfield_tabHover; box-shadow: none; }}
tabbar tab:selected, tabbar tab:selected:hover, dnd tab {{ color: @grassfield_ink; background-color: @grassfield_tab; box-shadow: inset 0 0 0 {line}px @grassfield_edge; }}
tabbar tabbox.single-tab {{ background: none; }}
tabbar tabbox.single-tab tab, tabbar tabbox.single-tab tab:hover {{ background: none; box-shadow: none; }}
tabbar tabbox > separator {{ margin-top: {(tall - value(control['segmentDividerHeight'])) // 2}px; margin-bottom: {(tall - value(control['segmentDividerHeight'])) // 2}px; }}
/* A message over the page or across it (the Store's NoticeBar.qml) */
toast {{
  color: @window_fg_color; background: @window_bg_color; border-radius: {value(store['noticeRadius'])}px; margin-bottom: {value(store['noticeBottom'])}px;
  box-shadow: 0 0 0 {value(store['noticeRimWidth'])}px @grassfield_noticeRim, {soft};
}}
banner > revealer > widget, banner > revealer > widget:backdrop {{ color: @window_fg_color; background-color: @card_bg_color; box-shadow: inset 0 -{line}px @grassfield_separator; }}
/* Alerts (AlertFrame.qml, AlertButtons.qml) */
dialog.alert sheet, dialog.alert > sheet, window.dialog.message {{ border-radius: {p['radiusAlert']}px; }}
window.messagedialog .response-area, dialog.alert .response-area {{ border-spacing: {value(control['alertButtonGap'])}px; }}
window.messagedialog .response-area > button, dialog.alert .response-area > button {{ min-height: {alert}px; padding: 0 {value(control['pushPadding'])}px; border-radius: {alert // 2}px; }}
"""


def libadwaita_css(tokens, name):
    """The libadwaita sheet of one accent: both appearances (the dark one under `@media (prefers-color-scheme: dark)`), the radii
    by role, the focus ring and the capsule. It is the user's GTK 4 stylesheet, laid over every GTK 4 app at the user's priority:
    the plain GTK 4 apps get the same values from their theme already."""
    light, dark = ({**p, **sheet_knob(tokens, p)} for p in (palette(tokens, name, False), palette(tokens, name, True)))

    def colours(p, indent):
        named = {**libadwaita_colours(p), **{f"grassfield_{k}": v for k, v in surface_colours(tokens, p).items()}}
        return "".join(f"{indent}@define-color {k} {v};\n" for k, v in named.items())

    def stronger(p):
        """What Increase Contrast changes among the sheet's own colours."""
        plain, more = surface_colours(tokens, p), surface_colours(tokens, p, True)
        return "".join(f"  @define-color grassfield_{k} {v};\n" for k, v in more.items() if v != plain[k])

    def capsule_rules(p, indent):
        lines = []
        of = lambda key: from_theme(key, p[key])  # noqa: E731
        for k in BUTTONS:
            disc = from_theme(f"{k}-disc", p["capsuleClose"] if k == "close" else p["capsuleAccent"])
            pressed = from_theme(f"{k}-pressed", p["capsuleClosePressed"] if k == "close" else p["capsuleAccentPressed"])
            img = lambda state: from_theme(f"{k}-{state}", symbol_image(4, tokens, p, k, state))  # noqa: E731
            sel = f"windowcontrols > button.{k}"
            lines += [f"{sel} {{ background-image: {img('rest')}; }}",
                      f"{sel}:backdrop {{ background-image: {img('backdrop')}; }}",
                      f"{sel}:hover, {sel}:hover:backdrop {{ background-color: {disc}; background-image: {img('hover')}; }}",
                      f"{sel}:active {{ background-color: {pressed}; background-image: {img('hover')}; }}"]
        lines += [f"windowcontrols {{ background-color: {of('capsuleFill')}; box-shadow: inset 0 0 0 1px {of('capsuleEdge')}; }}",
                  f"windowcontrols:hover {{ background-color: {of('capsuleHoverFill')}; box-shadow: inset 0 0 0 1px {of('capsuleHoverEdge')}; }}",
                  f"windowcontrols:hover:active {{ background-color: {of('capsulePressedFill')}; }}",
                  f"{FOCUSED}, {', '.join(FOCUS_ELSEWHERE)} {{ outline-color: {of('focusRing')}; }}",
                  f"link, button.link, link:visited, button.link:visited {{ color: {of('link')}; }}"]
        return "".join(indent + line + "\n" for line in lines)

    p = light
    rules = (sheet_widgets_css(tokens, light) + surfaces_css("sheet", tokens, {k: f"@grassfield_{k}" for k in surface_colours(tokens, light)})
             + sheet_controls_css(tokens, light, dark))
    rules = re.sub(r"@(\w+_\w+)", lambda found: from_theme(found[1], found[0]), rules)
    h, b, pad, gap, radius, glyph, inset = (p["capsuleHeight"], p["capsuleButton"], p["capsulePadding"], p["capsuleGap"],
                                            p["capsuleRadius"], p["capsuleGlyph"], p["capsuleInset"])
    margin = (GTK_BAR_HEIGHT - h) // 2
    return (f"/* GENERATED by ui/tools/gen-gtk-themes.py from ui/tokens/tokens.json (owner decision Q-26). Do not edit.\n"
            f"   The libadwaita sheet of the Grassfield {name} accent: the session links ~/.config/gtk-4.0/gtk.css to it while the\n"
            f"   Grassfield session runs (packaging/bin/grassfield-portal-config, apps/portal-settings). */\n"
            f"{colours(light, '')}"
            f"@media (prefers-color-scheme: dark) {{\n{colours(dark, '  ')}}}\n"
            f"@media (prefers-contrast: more) {{\n{stronger(light)}}}\n"
            f"@media (prefers-contrast: more) and (prefers-color-scheme: dark) {{\n{stronger(dark)}}}\n"
            f":root {{ --window-radius: {p['radiusWindow']}px; }}\n"
            f"/* The accent as text: libadwaita 1.6 and later derive it from the accent's fill and read no accent_color */\n"
            f":root {{ --accent-color: @accent_color; --destructive-color: @destructive_color; --error-color: @error_color; --warning-color: @warning_color; "
            f"--success-color: @success_color; }}\n"
            f"/* The horizon line, where libadwaita draws a thin mark in the accent's fill; its own colours over a picture or for an\n"
            f"   error stay */\n"
            f":root {{ --grassfield-line: {from_theme('grassfield_accent_line', '@grassfield_accent_line')}; }}\n"
            f"{', '.join(OWN_FILLS)} {{ --grassfield-line: var(--accent-bg-color); }}\n"
            f"{', '.join(LINE_MARKS)} {{ --accent-bg-color: var(--grassfield-line); }}\n"
            f"{', '.join(SOFT_MARKS)} {{ background: var(--grassfield-line); }}\n"
            f"/* A window that fills the display has square corners (libadwaita's own rule, which the line above would outweigh) */\n"
            f"window.maximized, window.fullscreen {{ --window-radius: 0px; }}\n"
            f"{rules}"
            f"/* Focus ring (R-8.3): on the widget that has the keyboard, it alone */\n"
            f"{FOCUSED} {{ outline-style: solid; outline-width: {p['focusWidth']}px; outline-offset: {p['focusGap']}px; }}\n"
            f"/* Capsule (window.* tokens; cahier des charges R-4.1) */\n"
            f"windowcontrols {{ min-height: {h - 2 * pad}px; padding: {pad}px; border-spacing: {gap}px; border-radius: {radius}px; "
            f"margin-top: calc({margin}px - {ADW_BAR_PADDING}); margin-bottom: calc({margin}px - {ADW_BAR_PADDING}); }}\n"
            f"windowcontrols:backdrop {{ background-color: transparent; }}\n"
            f"windowcontrols.start {{ margin-left: {inset - GTK_BAR_PADDING}px; }}\n"
            f"windowcontrols.end {{ margin-right: {inset - GTK_BAR_PADDING}px; }}\n"
            f"windowcontrols > button {{ min-width: {b}px; min-height: {b}px; margin: 0; padding: 0; border: none; border-radius: 50%; "
            f"background-color: transparent; background-repeat: no-repeat; background-position: center; "
            f"background-size: {glyph}px {glyph}px; box-shadow: none; }}\n"
            f"windowcontrols > button > image, windowcontrols > button:hover > image, windowcontrols > button:active > image {{ "
            f"opacity: 0; min-width: {glyph}px; min-height: {glyph}px; padding: 0; margin: 0; -gtk-icon-size: {glyph}px; "
            f"background: none; box-shadow: none; }}\n"
            f"{capsule_rules(light, '')}"
            f"@media (prefers-color-scheme: dark) {{\n{capsule_rules(dark, '  ')}}}\n"
            f"/* Increase Contrast doubles the capsule's outline in the ink (the header bar's text colour) */\n"
            f"@media (prefers-contrast: more) {{\n"
            f"  windowcontrols, windowcontrols:hover {{ box-shadow: inset 0 0 0 2px currentColor; }}\n}}\n")


def index_theme(name, dark, hc):
    title = theme_name(name, dark, hc)
    base = "high-contrast theme" if hc else "theme"
    return (f"[Desktop Entry]\nType=X-GNOME-Metatheme\nName={title}\n"
            f"Comment=Grassfield {name} accent over GTK's built-in {base} (generated)\nEncoding=UTF-8\n\n"
            f"[X-GNOME-Metatheme]\nGtkTheme={title}\n")


def themes(tokens):
    """(theme name, {relative path: text}) for every theme."""
    out = []
    for name in accent_names(tokens):
        for hc in (False, True):
            for dark in (False, True):
                p = palette(tokens, name, dark, hc)
                files = {"index.theme": index_theme(name, dark, hc),
                         "gtk-3.0/gtk.css": gtk3_css(name, dark, hc, p, tokens),
                         "gtk-4.0/gtk.css": gtk4_css(name, dark, hc, p, tokens)}
                files.update({f"gtk-3.0/{rel}": svg for rel, svg in gtk3_assets(tokens, p).items()})
                for filename, (want_dark, want_hc) in GTK3_VARIANTS.items():
                    target = theme_name(name, want_dark, hc if want_hc is None else want_hc)
                    files[f"gtk-3.0/{filename}"] = variant_css(3, name, dark, hc, filename, target)
                for filename, (want_dark, want_hc) in GTK4_VARIANTS.items():
                    files[f"gtk-4.0/{filename}"] = variant_css(4, name, dark, hc, filename, theme_name(name, dark or want_dark, want_hc))
                if not dark and not hc:
                    files["gtk-4.0/libadwaita.css"] = libadwaita_css(tokens, name)
                out.append((theme_name(name, dark, hc), files))
    return out


def source_styles(tokens):
    """{file name: text} of the two GtkSourceView 5 styles, "grassfield" and "grassfield-dark" (usage audit of 2026-12-24): an editor's
    page takes no colour of the GTK theme or of libadwaita's sheet, so GNOME Text Editor, the session's text editor (Q-63), kept
    GNOME's neutral grey beside the vegetal grounds. The page, its text, the line numbers and the current line come from the tokens;
    the syntax colours are the parent style's own. Each names the other, so an app that follows the appearance swaps them."""
    out = {}
    for dark in (False, True):
        p = palette(tokens, "multicolor", dark)
        ground, ink = p["groundView"], p["ink"]
        secondary = value(tokens["color"]["dark" if dark else "light"]["windowTextSecondary"])
        line = p["groundCard"]  # raised on the page, as a card on its window
        this, other = ("grassfield-dark", "grassfield") if dark else ("grassfield", "grassfield-dark")
        out[f"{this}.xml"] = "\n".join([
            '<?xml version="1.0" encoding="UTF-8"?>',
            "<!-- Generated by ui/tools/gen-gtk-themes.py from ui/tokens/tokens.json. Do not edit. -->",
            f'<style-scheme id="{this}" name="Grassfield{" Dark" if dark else ""}" parent-scheme="Adwaita{"-dark" if dark else ""}" version="1.0">',
            "  <author>Grassfield</author>",
            "  <description>The grounds and the text of Grassfield</description>",
            "  <metadata>",
            f'    <property name="variant">{"dark" if dark else "light"}</property>',
            f'    <property name="{"light" if dark else "dark"}-variant">{other}</property>',
            "  </metadata>",
            f'  <style name="text" foreground="{ink}" background="{ground}"/>',
            f'  <style name="cursor" foreground="{ink}"/>',
            f'  <style name="current-line" background="{line}"/>',
            f'  <style name="line-numbers" foreground="{secondary}" background="{ground}"/>',
            f'  <style name="current-line-number" foreground="{ink}" background="{line}"/>',
            "</style-scheme>",
            ""])
    return out


def main(argv):
    tokens = load()
    if argv[1:] == ["--list"]:
        print("\n".join(name for name, _ in themes(tokens)))
        return 0
    if len(argv) == 3 and argv[1] == "--icons":
        out = pathlib.Path(argv[2])
        out.mkdir(parents=True, exist_ok=True)
        for rel, text in window_icons(tokens).items():
            (out / rel).write_text(text)
        print(f"gen-gtk-themes: {len(WINDOW_ICONS)} window symbols in {out}")
        return 0
    if len(argv) == 3 and argv[1] == "--source-styles":
        out = pathlib.Path(argv[2])
        out.mkdir(parents=True, exist_ok=True)
        for rel, text in source_styles(tokens).items():
            (out / rel).write_text(text)
        print(f"gen-gtk-themes: {len(source_styles(tokens))} editor styles in {out}")
        return 0
    if len(argv) != 2 or argv[1].startswith("-"):
        print(__doc__, file=sys.stderr)
        return 2
    out = pathlib.Path(argv[1])
    for name, files in themes(tokens):
        for rel, text in files.items():
            path = out / name / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
    print(f"gen-gtk-themes: {len(themes(tokens))} themes in {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
