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
components of the same names draw them; not in -hc), the keyboard focus
ring (R-8.3) and the title buttons of client-side header bars, drawn as the capsule of the compositor plugin and the apps
(cahier des charges R-4.1; GTK 3 header bars and GTK 4 window controls).

Variants. GTK 4 picks a file of the theme by the interface's colour scheme and contrast (GTK 4.24: gtk.css, gtk-dark.css,
gtk-hc.css, gtk-hc-dark.css) and falls back to its own Default stylesheet when the file is missing; GTK 3 loads gtk-dark.css
for an app that prefers the dark variant. Every theme ships each of them: gtk.css is the theme's own (its name says the
appearance and contrast), and each variant file imports the gtk.css of the theme of the same accent whose name says what the
variant asks (GTK 3 keeps the theme's contrast).

The libadwaita sheet (owner decision Q-26). libadwaita apps read no GTK theme; GTK 4 lays the user's
$XDG_CONFIG_HOME/gtk-4.0/gtk.css over them (and over every other GTK 4 app). Grassfield-<accent>/gtk-4.0/libadwaita.css, one
per accent, holds libadwaita's named colours (accent, window, view, header bar, cards, popovers, dialogs, sidebars) for both
appearances (`@media (prefers-color-scheme: dark)`), the radii by role, the shapes of the controls, the focus ring and the
capsule. The session links the
user's file to it (packaging/bin/grassfield-portal-config, apps/portal-settings); never through GTK_THEME.

The Settings portal backend names the theme of the current appearance, accent and contrast in org.gnome.desktop.interface
gtk-theme (apps/portal-settings/src/portalvalues.h); GTK 3 apps read it with GTK_USE_PORTAL=1, GTK 4 apps with
GDK_DEBUG=portals. Increase Contrast keeps the colours below (the shell's contrastBoost does not change the accent either):
GTK's high-contrast stylesheet draws the stronger borders and separators.

Colours (the same rules as the shell, Accent.js):
  accent      thin marks without text (sliders, progress, tab underline): the appearance's accent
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
              the Grassfield apps do; GTK's high-contrast widgets stay): the window ground, views and lists are the appearance's
              windowBackground, cards, boxed lists, menus and popovers its groupFill (owner decision Q-48), header bars the
              plugin's own title bar colour (titlebar.background*), text its text colour
  widgets     fields fieldFill (light; the text colour at the control fill opacity in dark, as the shared TextField), buttons
              the control fill (Button.qml), radii radius.control, menus radius.menu with rows at radius.highlight, popovers
              radius.popover (docs/design-system.md sections 6.1, 12.6 to 12.8)
Borders, pressed and hovered fills are the shell's overlays made opaque here (material.borderOpacity, material.hoverOpacity,
control.pressedOpacity over the appearance's materialBorder and hover colours), so the CSS needs no colour function of either GTK
version. The selected tab's indicator keeps GTK's own width (gtk.tabIndicatorWidth); visited links stay blue.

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


def widgets(tokens, dark, ground, view):
    """The widgets drawn from the tokens (docs/design-system.md sections 6.1, 12.6 to 12.8; the shared TextField, Button and
    MenuItem of Grassfield.Ui), as opaque colours over the window ground."""
    color, material, control, radius = tokens["color"], tokens["material"], tokens["control"], tokens["radius"]
    appearance = color["dark" if dark else "light"]
    text, fill = value(appearance["text"]), value(appearance["fill"])
    border, overlay = value(appearance["materialBorder"]), value(appearance["hover"])
    fill_opacity = value(material["fillOpacity" if dark else "fillOpacityLight"])
    button = mix(ground, fill, fill_opacity)
    field = mix(ground, fill, fill_opacity) if dark else value(appearance["fieldFill"])
    return {"fieldBg": field, "fieldText": text if dark else value(appearance["fieldText"]),
            "fieldBorder": mix(field, border, value(material["borderOpacity"])),
            "placeholder": value(appearance["fieldPlaceholder"]),
            "buttonBg": button, "buttonBorder": mix(button, border, value(material["borderOpacity"])),
            "buttonHover": mix(button, overlay, value(material["hoverOpacity"])),
            "buttonActive": mix(button, overlay, value(control["pressedOpacity"])),
            "viewHover": mix(view, overlay, value(material["hoverOpacity"])),
            "separator": mix(ground, value(appearance["separator"]),
                             value(material["separatorOpacity" if dark else "separatorOpacityLight"])),
            "textSecondary": value(appearance["windowTextSecondary"]),
            "inactiveSelection": value(appearance["inactiveSelection"]),
            "radiusControl": value(radius["control"]), "radiusMenu": value(radius["menu"]),
            "radiusHighlight": value(radius["highlight"]), "radiusPopover": value(radius["popover"]),
            "radiusGroup": value(radius["group"]), "radiusWindow": value(radius["sheet"]), "radiusAlert": value(radius["alert"]),
            "menuPadding": value(tokens["menu"]["padding"]), "menuRow": value(tokens["menu"]["itemHeight"]),
            "controlHeight": value(control["buttonHeight"])}


def palette(tokens, name, dark):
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
    # The shell's overlays: hover and pressed lay the appearance's hover colour on a fill, a border its material border colour.
    overlay, border = value(appearance["hover"]), value(appearance["materialBorder"])
    # Owner decision Q-48 (UI audit of 2026-12-12, C4): a third-party window has the Grassfield apps' ground, windowBackground,
    # its views and lists too (Files' list is on it); cards, boxed lists and popovers are raised on groupFill, as Settings' groups.
    grounds = {"groundWindow": window, "groundView": window, "groundCard": ground_card, "ink": text,
               "groundTitlebar": value(tokens["titlebar"]["backgroundDark" if dark else "backgroundLight"]),
               "groundSidebar": value(appearance["sidebarFill"])}
    return {**grounds, **capsule(tokens, dark, text, accent, accent_text), **widgets(tokens, dark, grounds["groundWindow"], window),
            "dark": dark, "accent": accent, "accentText": accent_text, "accentInk": accent_ink, "accentLine": accent_line,
            "selection": selection, "selectionText": selection_text,
            "highlight": accent, "highlightText": accent_text, "focus": focus,
            "focusRing": with_alpha(focus, value(tokens["control"]["focusOutlineOpacity"])), "link": link,
            "focusWidth": value(tokens["control"]["focusOutline"]), "focusGap": value(tokens["control"]["focusGap"]),
            "selectionBorder": mix(selection, border, value(tokens["material"]["borderOpacity"])),
            "selectionHover": mix(selection, overlay, value(tokens["material"]["hoverOpacity"])),
            "selectionActive": mix(selection, overlay, value(tokens["control"]["pressedOpacity"])),
            "knob": value(appearance["knob"]),
            "tabIndicator": value(tokens["gtk"]["tabIndicatorWidth"]), "window": window, "text": text}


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


def widgets_css(version, p):
    """Fields, buttons, tabs, menus and popovers, header bars, from the tokens (not in -hc: GTK's high-contrast drawing stays).
    GTK's built-in stylesheets draw them in literal greys that no @define-color reaches, so each gets explicit rules."""
    ink, field, ftext, fborder = p["ink"], p["fieldBg"], p["fieldText"], p["fieldBorder"]
    button, bborder, bhover, bactive = p["buttonBg"], p["buttonBorder"], p["buttonHover"], p["buttonActive"]
    control, menu, highlight, popover = p["radiusControl"], p["radiusMenu"], p["radiusHighlight"], p["radiusPopover"]
    hl, hlt, sep, view, ground = p["highlight"], p["highlightText"], p["separator"], p["groundView"], p["groundWindow"]
    pad = p["menuPadding"]
    if version == 3:
        return f"""
/* Widgets from the tokens (docs/design-system.md sections 6.1, 12.6 to 12.8) */
entry, spinbutton:not(.vertical), spinbutton.vertical entry {{
  color: {ftext}; background-color: {field}; background-image: none; border-color: {fborder}; border-radius: {control}px;
  box-shadow: none;
}}
entry:backdrop, spinbutton:not(.vertical):backdrop {{ background-color: {field}; border-color: {fborder}; }}
button, headerbar button {{
  color: {ink}; background-color: {button}; background-image: none; border-color: {bborder}; border-radius: {control}px;
  box-shadow: none; text-shadow: none; -gtk-icon-shadow: none;
}}
button:hover, headerbar button:hover {{ background-color: {bhover}; background-image: none; }}
button:active, button:checked, headerbar button:active, headerbar button:checked {{ background-color: {bactive}; background-image: none; }}
button:backdrop, headerbar button:backdrop {{ background-color: {button}; background-image: none; border-color: {bborder}; }}
button.flat:hover {{ background-color: {bhover}; background-image: none; border-color: transparent; box-shadow: none; }}
notebook > header {{ background-color: {ground}; border-color: {sep}; }}
notebook > header > tabs > tab {{ color: {ink}; }}
notebook > header > tabs > tab:hover {{ background-color: {bhover}; }}
notebook > header > tabs > tab:checked {{ background-color: {view}; }}
notebook > stack:not(:only-child) {{ background-color: {view}; }}
menu, .menu, .context-menu {{ padding: {pad}px; border-radius: {menu}px; border: none; }}
.csd.popup decoration {{ border-radius: {menu}px; }}
menu menuitem, .menu menuitem, .context-menu menuitem {{ border-radius: {highlight}px; min-height: {p['menuRow'] - 8}px; }}
menu menuitem:hover, .menu menuitem:hover, .context-menu menuitem:hover {{ color: {hlt}; background-color: {hl}; }}
menu menuitem:hover label, .menu menuitem:hover label, .context-menu menuitem:hover label {{ color: {hlt}; }}
popover.background {{ border-radius: {popover}px; border-color: {sep}; }}
headerbar, .titlebar:not(headerbar) {{ border-color: {sep}; box-shadow: none; }}
"""
    return f"""
/* Widgets from the tokens (docs/design-system.md sections 6.1, 12.6 to 12.8) */
entry, spinbutton:not(.vertical), spinbutton.vertical > text, passwordentry, searchbar entry {{
  color: {ftext}; background-color: {field}; background-image: none; border-radius: {control}px;
  box-shadow: inset 0 0 0 1px {fborder};
}}
entry > text > placeholder, text > placeholder {{ color: {p['placeholder']}; }}
button {{ color: {ink}; background-color: {button}; background-image: none; border-radius: {control}px; box-shadow: inset 0 0 0 1px {bborder}; }}
button:hover {{ background-color: {bhover}; }}
button:active, button:checked {{ background-color: {bactive}; }}
button.flat:hover, .toolbar > button:hover, headerbar button.flat:hover {{ background-color: {bhover}; }}
button.flat:active, button.flat:checked {{ background-color: {bactive}; }}
button.suggested-action, button.destructive-action {{ border-radius: {control}px; }}
notebook > header {{ background-color: {ground}; box-shadow: inset 0 -1px {sep}; }}
notebook > header > tabs > tab {{ color: {ink}; }}
notebook > header > tabs > tab:hover {{ background-color: {bhover}; }}
notebook > header > tabs > tab:checked {{ background-color: {view}; }}
notebook > stack:not(:only-child) {{ background-color: {view}; }}
popover > contents {{ border-radius: {popover}px; box-shadow: 0 0 0 1px {sep}; }}
popover.menu > contents {{ border-radius: {menu}px; padding: {pad}px; }}
popover.menu modelbutton, popover.menu > contents > * > * > modelbutton {{ border-radius: {highlight}px; min-height: {p['menuRow']}px; }}
popover.menu modelbutton:hover, popover.menu modelbutton:selected, popover.menu modelbutton:focus {{ color: {hlt}; background-color: {hl}; }}
popover.menu modelbutton:hover accelerator, popover.menu modelbutton:selected accelerator {{ color: {hlt}; }}
headerbar, headerbar:backdrop {{ box-shadow: inset 0 -1px {sep}; border-color: {sep}; }}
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


def control_colours(tokens, p):
    """The colours of the controls' shapes in a theme (docs/design-system.md section 12.7; Toggle, CheckBox, RadioButton, Slider,
    ProgressBar, ScrollBar and Tooltip of Grassfield.Ui), as CSS values."""
    dark = p["dark"]
    control, material = tokens["control"], tokens["material"]
    appearance = tokens["color"]["dark" if dark else "light"]
    fill, edge, over, shadow = (value(appearance[k]) for k in ("fill", "materialBorder", "hover", "shadow"))
    off_edge = with_alpha(edge, value(control["offEdgeOpacity"]))
    # White on the fill under control.knobMinContrast: the knob is outlined in the fill's text colour (Accent.js knobOutlined).
    on_edge = p["selectionText"] if knob_outlined(tokens, p["knob"], p["selection"]) else None
    return {"offTrack": with_alpha(fill, value(material["fillOpacity"]) if dark else value(control["toggleOffTrackOpacity"])),
            "offFill": with_alpha(fill, value(material["fillOpacity" if dark else "fillOpacityLight"])),
            "offEdge": off_edge, "knobOffEdge": None if dark else off_edge, "knobOnEdge": on_edge,
            "hover": with_alpha(over, value(material["hoverOpacity"])), "pressed": with_alpha(over, value(control["pressedOpacity"])),
            "on": p["selection"], "mark": p["selectionText"],
            "onDisabled": with_alpha(p["selection"], value(material["disabledOpacity"])),
            "offEdgeDisabled": with_alpha(edge, round(value(control["offEdgeOpacity"]) * value(material["disabledOpacity"]), 3)),
            "knob": p["knob"], "knobPressed": value(appearance["knobPressed"]),
            "knobShadow": with_alpha(shadow, value(control["knobShadowOpacity"])),
            "knobLine": with_alpha(shadow, value(material["borderOpacity"])),
            "line": p["accentLine"], "track": with_alpha(p["accentLine"], value(tokens["horizon"]["trackOpacity"])),
            "stop": with_alpha(p["ink"], value(control["sliderStopOpacity"])),
            "thumb": with_alpha(p["ink"], value(control["scrollbarThumbOpacity"])),
            "thumbPressed": with_alpha(p["ink"], value(control["scrollbarPressedOpacity"])),
            "tip": p["groundCard"], "tipText": p["ink"], "tipEdge": p["separator"]}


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

    line = "var(--accent-bg-color, currentColor)"
    shadow = value(tokens["color"]["light"]["shadow"])
    return {"offTrack": ink(value(control["toggleOffTrackOpacity"])), "offFill": ink(value(material["fillOpacityLight"])),
            "offEdge": ink("var(--grassfield-off-edge)"), "knobOffEdge": "@grassfield_knob_off_edge",
            "knobOnEdge": "var(--grassfield-knob-on-edge, @grassfield_knob_on_edge)", "onLine": "var(--grassfield-on-line, transparent)",
            "hover": ink(value(material["hoverOpacity"])), "pressed": ink(value(control["pressedOpacity"])),
            "hoverOn": ink(value(material["hoverOpacity"]), "@window_fg_color"), "pressedOn": ink(value(control["pressedOpacity"]), "@window_fg_color"),
            "on": None, "around": " color: inherit;",
            "knob": value(tokens["color"]["light"]["knob"]), "knobPressed": value(tokens["color"]["light"]["knobPressed"]),
            "knobShadow": with_alpha(shadow, value(control["knobShadowOpacity"])),
            "knobLine": with_alpha(shadow, value(material["borderOpacity"])),
            "line": None, "track": f"color-mix(in srgb, {line} var(--grassfield-track), transparent)",
            "stop": ink(value(control["sliderStopOpacity"])),
            "thumb": ink("var(--grassfield-thumb)"), "thumbPressed": ink(value(control["scrollbarPressedOpacity"])),
            "tip": "@popover_bg_color", "tipText": "@popover_fg_color", "tipEdge": ink("var(--grassfield-edge)", "@popover_fg_color")}


def percent(x):
    return f"{num(x * 100)}%"


def controls_css(version, tokens, c, mark):
    """The shapes of Grassfield.Ui's controls on GTK's nodes (docs/design-system.md sections 12.7 and 12.22): the switch, the check
    box and the radio button, the slider, the progress and level bars (the horizon line), the scroll bar and the tooltip. `version`
    is 3 or 4 (`c` from control_colours) or "sheet" (sheet_colours: a colour that is None is left to the toolkit); mark(name) is the
    image of a check box's mark. Not in the -hc themes, where GTK's high-contrast widgets stay; the sheet lies over GTK 4's too, with its
    own Increase Contrast values.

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
        return f"{', '.join(f'{b} {switch}' for b in bars)} {{ margin-top: {(height - hit) // 2}px; margin-bottom: {(height - hit) // 2}px; }}"

    def knob(edge):
        """A knob's shadows: its edge inside, when it has one, and its soft shadow."""
        drawn = f"inset 0 0 0 {line}px {edge}, " if edge else ""
        return f"box-shadow: {drawn}0 {get('knobShadowOffsetY')}px {get('knobShadowBlur')}px {c['knobShadow']};"

    def paint(colour):
        return f" background-color: {colour};" if colour else ""

    # GTK 3 has one node more (`contents`) in the sliders and the scroll bars: the descendants are named, not the children.
    switch = f"switch{OWN}"
    every = functools.partial(check_boxes, version)
    scale, progress, level = f"scale{OWN}:not(.color)", f"progressbar{OWN}:not(.osd)", f"levelbar{OWN}"
    scroll, tip = f"scrollbar{OWN}", f"tooltip{OWN}"
    on_edge = f"inset 0 0 0 {line}px {c['onLine']}" if "onLine" in c else "none"
    around = c.get("around", "")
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
{switch}:checked slider {{ {knob(c['knobOnEdge'])} }}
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
{every(':checked')}, {every(':indeterminate')} {{{paint(c['on'])} background-clip: border-box; border-color: {c['on'] or c['onLine']}; }}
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
{scale}:hover slider {{ background-image: image({c['knobLine']}); }}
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
{scroll}, {scroll} trough, scrolledwindow junction{OWN} {{ margin: 0; padding: 0; border: none; background: none; box-shadow: none; outline: none; opacity: 1; }}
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
        # The ink over what is on is the window's, not the mark's; a tree's cell has no parent to take a colour from.
        over_on = {state: f"{switch}:checked{state}, {every(f':checked{state}')}, {every(f':indeterminate{state}')}" for state in (":hover", ":active")}
        out += f"{over_on[':hover']} {{ background-image: image({c['hoverOn']}); }}\n{over_on[':active']} {{ background-image: image({c['pressedOn']}); }}\n"
        out += f"{cells(':not(:checked):not(:indeterminate)')} {{ color: var(--grassfield-cell-ink, @window_fg_color); }}\n"
    return out


# What GTK's sliders keep between the widget's side and the knob at the end of its travel (12 px of padding, a knob 9 px past it).
SCALE_ROOM = 3


def sheet_hints_css(tokens, p):
    """What a GTK 4 theme tells the libadwaita sheet, which lies over every GTK 4 application (user priority): the marks and the knob's
    edge that go with this theme's own fill. An application of libadwaita does not read the theme, and the sheet falls back on those of
    the accent."""
    marks = "".join(f" --grassfield-{name}: {mark_image(4, tokens, name, p['selectionText'])};" for name in MARKS)
    edge = p["selectionText"] if knob_outlined(tokens, p["knob"], p["selection"]) else "transparent"
    return f"""
/* For the sheet over the applications of GTK 4 (libadwaita.css): what goes with this theme's fill */
:root {{{marks} --grassfield-knob-on-edge: {edge}; }}
{ROW}, {cells(':selected:not(:backdrop)')} {{ --grassfield-on-line: {p['selectionText']}; --grassfield-cell-ink: {p['selectionText']}; }}
"""


def line_css(places):
    """The horizon line's two colours by place: (an ancestor's selector and a space or nothing, the filled part, the rest or None)."""
    fills = (f"scale{OWN}:not(.color) highlight", f"progressbar{OWN}:not(.osd) progress", f"levelbar{OWN} block.filled")
    tracks = (f"scale{OWN}:not(.color) trough", f"progressbar{OWN}:not(.osd) trough", f"levelbar{OWN} block.empty")
    return "".join(f"{', '.join(where + sel for sel in group)} {{ background-color: {colour}; }}\n"
                   for where, line, track in places for group, colour in ((fills, line), (tracks, track)) if colour)


def lines_elsewhere_css(tokens, p, over):
    """The line on a selected row, in its text colour, and over a picture (`over`: the dark appearance's palette)."""
    return line_css([(f"{ROW} ", p["selectionText"], with_alpha(p["selectionText"], value(tokens["horizon"]["trackOpacity"]))),
                     (f"{OSD} ", over["ink"], with_alpha(over["ink"], value(tokens["material"]["disabledOpacity"])))])


def theme_controls_css(version, tokens, p, over):
    """controls_css for a theme, then what the line and what is off look like on a selected row and over a picture (`over`: the dark
    appearance's palette)."""
    c, o = control_colours(tokens, p), control_colours(tokens, over)
    out = controls_css(version, tokens, c, lambda name: mark_image(3, tokens, name, c["mark"]) if version == 3 else f"var(--grassfield-{name})")
    out += line_css([("", c["line"], None)]) + lines_elsewhere_css(tokens, p, over)
    row, line, edge = ROW, p["selectionText"], value(tokens["control"]["borderWidth"])
    if version != 3:
        out += f"{KNOB_FOCUS} {{ outline-color: {p['focusRing']}; }}\n"
    return out + f"""{row} switch{OWN}:checked, {OSD} switch{OWN}:checked {{ box-shadow: inset 0 0 0 {edge}px {line}; }}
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
stacksidebar list, stacksidebar row, .sidebar, .sidebar:backdrop, placessidebar list {{ background-color: {p["groundSidebar"]}; }}
headerbar, .titlebar:not(headerbar), headerbar:backdrop, .titlebar:not(headerbar):backdrop {{
  background-color: {gt};
  background-image: none;
}}
"""


def gtk3_hc_rows_css(p):
    """GTK 3's own high-contrast controls on a selected row, where that stylesheet draws their edges in its blue: the edges and the filled
    part of a line in the row's text colour, the rest of the line clear."""
    out = ""
    for state, text in ((":not(:backdrop)", p["selectionText"]), (":backdrop", p["ink"])):
        row = f"row:selected{state} "
        line = [f"progressbar{OWN}" + " {}", f"scale{OWN}" + " {}"]
        edges = [f"switch{OWN}", f"switch{OWN} slider", f"scale{OWN} slider"] + [n.format(part) for n in line for part in ("trough", "fill")]
        filled = [line[0].format("progress"), line[1].format("highlight")]
        out += f"{', '.join(row + n for n in edges + filled)} {{ border-color: {text}; }}\n"
        out += f"{', '.join(row + n.format(part) for n in line for part in ('trough', 'fill'))} {{ background-color: transparent; background-image: none; }}\n"
        out += f"{', '.join(row + n for n in filled)} {{ background-color: {text}; background-image: none; }}\n"
    return out


def gtk3_css(name, dark, hc, p, tokens):
    line, s, st, link = p["accentLine"], p["selection"], p["selectionText"], p["link"]
    hl, hlt, sb, w = p["highlight"], p["highlightText"], p["selectionBorder"], p["tabIndicator"]
    # Increase Contrast keeps the Grassfield grounds (UI audit of 2026-12-12, A2: the -hc themes fell back to HighContrast's greys,
    # while the Grassfield apps keep their grounds and strengthen their edges); GTK's high-contrast drawing of the widgets stays.
    plain = gtk3_grounds(p) + (gtk3_hc_rows_css(p) if hc else widgets_css(3, p) + theme_controls_css(3, tokens, p, palette(tokens, name, True)))
    # A window that is not active selects in the inactive selection colour (R-4.1.8), with Increase Contrast too, as the apps do.
    inactive, inactive_text = p["inactiveSelection"], p["ink"]
    return header(name, dark, hc, 3) + f"""@import url("{GTK3_IMPORT[dark, hc]}");
{plain}{capsule_css(3, hc, p, tokens)}
@define-color theme_selected_bg_color {s};
@define-color theme_selected_fg_color {st};
@define-color theme_unfocused_selected_bg_color {inactive};
@define-color theme_unfocused_selected_fg_color {inactive_text};

/* Selected rows and cells */
*:selected, *:selected:focus, .view:selected, .view:selected:focus, iconview:selected, treeview.view:selected, treeview.view:selected:focus, row:selected, row.activatable:selected:hover, row.activatable:selected.has-open-popup,
flowboxchild:selected, calendar:selected {{
  background-color: {s};
  color: {st};
}}
*:selected:backdrop, .view:selected:backdrop, row:selected:backdrop, treeview.view:selected:backdrop, iconview:selected:backdrop,
flowboxchild:selected:backdrop {{
  background-color: {inactive};
  color: {inactive_text};
}}

/* Selected text */
.view text:selected, textview text:selected, selection, selection:focus, selection:backdrop, .view text selection,
textview text selection, entry selection, label selection, spinbutton selection {{
  background-color: {hl};
  color: {hlt};
}}

/* Default and suggested actions */
button.suggested-action, button.suggested-action:backdrop, button.suggested-action:checked {{
  color: {st};
  background-color: {s};
  background-image: none;
  border-color: {sb};
  text-shadow: none;
  -gtk-icon-shadow: none;
}}
button.suggested-action:hover {{ background-color: {p["selectionHover"]}; background-image: none; }}
button.suggested-action:active, button.suggested-action:checked:hover {{ background-color: {p["selectionActive"]}; background-image: none; }}

/* Checked boxes, radios and switches */
check:checked, check:indeterminate, radio:checked, radio:indeterminate,
check:checked:hover, check:indeterminate:hover, radio:checked:hover, radio:indeterminate:hover,
check:checked:active, check:indeterminate:active, radio:checked:active, radio:indeterminate:active,
check:checked:backdrop, check:indeterminate:backdrop, radio:checked:backdrop, radio:indeterminate:backdrop {{
  color: {st};
  background-color: {s};
  background-image: none;
  border-color: {sb};
}}
switch:checked, switch:checked:hover, switch:checked:backdrop {{
  color: {st};
  background-color: {s};
  background-image: none;
  border-color: {sb};
}}
switch:checked slider, switch:checked:hover slider, switch:checked:backdrop slider {{ border-color: {sb}; }}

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
/* Selected tabs */
notebook > header.top > tabs > tab:checked {{ box-shadow: inset 0 -{w}px {line}; }}
notebook > header.bottom > tabs > tab:checked {{ box-shadow: inset 0 {w}px {line}; }}
notebook > header.left > tabs > tab:checked {{ box-shadow: inset -{w}px 0 {line}; }}
notebook > header.right > tabs > tab:checked {{ box-shadow: inset {w}px 0 {line}; }}

/* Menu items under the pointer (docs/design-system.md section 12.6) */
menu menuitem:hover, .menu menuitem:hover, .context-menu menuitem:hover {{
  color: {hlt};
  background-color: {hl};
}}

/* Links: one blue in every accent (link buttons colour their label) */
*:link, button:link, button:link > label, *:link:hover, button:hover:link, button:link > label:hover, *:link:active,
button:active:link, button:link > label:active, *:link:backdrop, button:backdrop:link, button:link > label:backdrop {{
  color: {link};
}}
*:link:visited, button:visited, button:visited > label, button:link > label:visited, button:visited > label:visited {{
  color: {link};
}}
"""


def gtk4_grounds(p):
    """The vegetal grounds of GTK 4's Default (not in the -hc themes): window, views and lists, popovers, header bars."""
    gw, gv, gt, ink = p["groundWindow"], p["groundView"], p["groundTitlebar"], p["ink"]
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
popover > contents, popover > arrow, popover.menu > contents {{ background-color: {p["groundCard"]}; }}
headerbar, headerbar:backdrop {{ background-color: {gt}; background-image: none; }}
.navigation-sidebar, stacksidebar, stacksidebar > scrolledwindow > viewport > list, .sidebar {{ background-color: {p["groundSidebar"]}; }}
"""


def gtk4_css(name, dark, hc, p, tokens):
    line, s, st, link = p["accentLine"], p["selection"], p["selectionText"], p["link"]
    hl, hlt, sb, w = p["highlight"], p["highlightText"], p["selectionBorder"], p["tabIndicator"]
    # Increase Contrast keeps the grounds (A2), and a window that is not active selects in inactiveSelection (R-4.1.8; UI audit of
    # 2026-12-12, A3: GTK 4 kept the accent in a window in the background, GTK 3, Qt and the Grassfield apps did not).
    over = palette(tokens, name, True)
    plain = gtk4_grounds(p) + sheet_hints_css(tokens, p) + (lines_elsewhere_css(tokens, p, over) if hc else widgets_css(4, p) + theme_controls_css(4, tokens, p, over))
    inactive, inactive_text = p["inactiveSelection"], p["ink"]
    return header(name, dark, hc, 4) + f"""@import url("{GTK4_IMPORT[dark, hc]}");
{plain}{capsule_css(4, hc, p, tokens)}
@define-color theme_selected_bg_color {s};
@define-color theme_selected_fg_color {st};
@define-color theme_unfocused_selected_bg_color {inactive};
@define-color theme_unfocused_selected_fg_color {inactive_text};

/* A window that is not active: its selection in inactiveSelection (R-4.1.8) */
window:backdrop *:selected, window:backdrop row:selected, window:backdrop .view:selected, window:backdrop iconview:selected,
window:backdrop gridview > child:selected, window:backdrop listview > row:selected,
window:backdrop columnview > listview > row:selected, window:backdrop treeview.view:selected, window:backdrop columnview.view:selected,
window:backdrop row.activatable:selected:hover, window:backdrop flowbox > flowboxchild:selected {{
  background-color: {inactive};
  color: {inactive_text};
}}

/* Selected rows and cells */
*:selected, row:selected, .view:selected, .view:selected:focus, textview > text:selected, iconview:selected,
gridview > child:selected, listview > row:selected, columnview > listview > row:selected, flowbox > flowboxchild:selected,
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

/* Default and suggested actions */
button.suggested-action, button.suggested-action:checked {{
  color: {st};
  background-color: {s};
  background-image: none;
  border-color: {sb};
  box-shadow: none;
}}
button.suggested-action:hover {{ background-color: {p["selectionHover"]}; background-image: none; }}
button.suggested-action:active, button.suggested-action:checked:hover {{ background-color: {p["selectionActive"]}; background-image: none; }}
button.suggested-action.flat, button.suggested-action.flat:disabled {{ color: {p["accentInk"]}; }}

/* Checked boxes, radios and switches */
check:checked, check:indeterminate, radio:checked, radio:indeterminate,
check:checked:hover, check:indeterminate:hover, radio:checked:hover, radio:indeterminate:hover,
check:checked:active, check:indeterminate:active, radio:checked:active, radio:indeterminate:active {{
  color: {st};
  background-color: {s};
  background-image: none;
  border-color: {sb};
}}
switch:checked, switch:checked:hover {{
  color: {st};
  background-color: {s};
  background-image: none;
  border-color: {sb};
}}
switch:checked > slider, row:selected switch > slider, row:selected switch > slider:checked {{ border-color: {sb}; }}

/* Progress bars, sliders and level bars */
progressbar > trough > progress, scale > trough > highlight, scale > trough > fill, levelbar > trough > block.filled,
entry > progress > trough > progress {{
  background-color: {line};
  background-image: none;
  border-color: {line};
}}
{focus_css(4, p)}
/* Selected tabs */
notebook > header.top > tabs > tab:checked {{ box-shadow: inset 0 -{w}px {line}; }}
notebook > header.bottom > tabs > tab:checked {{ box-shadow: inset 0 {w}px {line}; }}
notebook > header.left > tabs > tab:checked {{ box-shadow: inset -{w}px 0 {line}; }}
notebook > header.right > tabs > tab:checked {{ box-shadow: inset {w}px 0 {line}; }}

/* Menu items under the pointer (docs/design-system.md section 12.6) */
popover.menu modelbutton:hover, popover.menu modelbutton:selected {{ color: {hlt}; background-color: {hl}; }}
popover.menu modelbutton:hover check, popover.menu modelbutton:selected check {{ color: {hlt}; }}
popover.menu radio:checked {{ color: {st}; }}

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
    return {"accent_bg_color": p["accent"], "accent_fg_color": p["accentText"], "accent_color": p["accentInk"],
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
            "grassfield_inactive_selection": p["inactiveSelection"], "grassfield_accent_line": p["accentLine"],
            "grassfield_knob_off_edge": p["knobOffEdge"] or "transparent", "grassfield_knob_on_edge": p["knobOnEdge"] or "transparent"}


def sheet_knob(tokens, p):
    """The edges of a switch's knob in the sheet, where what is on is filled with the accent (control_colours: the selection)."""
    edge = with_alpha(value(tokens["color"]["light"]["materialBorder"]), value(tokens["control"]["offEdgeOpacity"]))
    return {"knobOffEdge": None if p["dark"] else edge, "knobOnEdge": p["accentText"] if knob_outlined(tokens, p["knob"], p["accent"]) else None}


def sheet_controls_css(tokens, light, dark):
    """controls_css for the libadwaita sheet, whose marks come in the accent's text colour of each appearance; over a picture, where
    libadwaita's fill is white, in the light appearance's text colour. Its variables are how strong the edge of what is off, the line's
    track, the tooltip's edge and the scroll bar are, each with its Increase Contrast value, which adds the edge of what is on."""
    control, material, track = tokens["control"], tokens["material"], tokens["horizon"]["trackOpacity"]
    def image(colour):
        return lambda name: f"var(--grassfield-{name}, {mark_image(4, tokens, name, colour)})"

    def marks(colour, where=""):
        nodes = (("check", ":checked", "checkmark"), ("check", ":indeterminate", "minus"), ("radio", ":indeterminate", "minus"), ("radio", ":checked", "dot"))
        return "".join(f"{check_boxes('sheet', state, (node,), where)} {{ -gtk-icon-source: {image(colour)(name)}; }}\n"
                       for node, state, name in nodes)

    def levels(name, thumb):
        return (f"--grassfield-off-edge: {percent(control['offEdgeOpacity'][name])}; --grassfield-track: {percent(track[name])}; "
                f"--grassfield-edge: {percent(material['borderOpacity'][name])}; --grassfield-thumb: {percent(value(control[thumb]))};")

    more = "--grassfield-on-line: color-mix(in srgb, @window_fg_color var(--grassfield-edge), transparent);"
    return (f":root {{ {levels('value', 'scrollbarThumbOpacity')} }}\n"
            f"@media (prefers-contrast: more) {{ :root {{ {levels('increaseContrast', 'scrollbarPressedOpacity')} {more} }} }}"
            f"{controls_css('sheet', tokens, sheet_colours(tokens), image(light['accentText']))}"
            f"@media (prefers-color-scheme: dark) {{\n{marks(dark['accentText'])}}}\n{marks(light['ink'], '.osd ')}")


def libadwaita_css(tokens, name):
    """The libadwaita sheet of one accent: both appearances (the dark one under `@media (prefers-color-scheme: dark)`), the radii
    by role, the focus ring and the capsule. It is the user's GTK 4 stylesheet, laid over every GTK 4 app at the user's priority:
    the plain GTK 4 apps get the same values from their theme already."""
    light, dark = ({**p, **sheet_knob(tokens, p)} for p in (palette(tokens, name, False), palette(tokens, name, True)))

    def colours(p, indent):
        return "".join(f"{indent}@define-color {k} {v};\n" for k, v in libadwaita_colours(p).items())

    def capsule_rules(p, indent):
        lines = []
        for k in BUTTONS:
            disc = p["capsuleClose"] if k == "close" else p["capsuleAccent"]
            pressed = p["capsuleClosePressed"] if k == "close" else p["capsuleAccentPressed"]
            img = lambda state: symbol_image(4, tokens, p, k, state)  # noqa: E731
            sel = f"windowcontrols > button.{k}"
            lines += [f"{sel} {{ background-image: {img('rest')}; }}",
                      f"{sel}:backdrop {{ background-image: {img('backdrop')}; }}",
                      f"{sel}:hover, {sel}:hover:backdrop {{ background-color: {disc}; background-image: {img('hover')}; }}",
                      f"{sel}:active {{ background-color: {pressed}; background-image: {img('hover')}; }}"]
        lines += [f"windowcontrols {{ background-color: {p['capsuleFill']}; box-shadow: inset 0 0 0 1px {p['capsuleEdge']}; }}",
                  f"windowcontrols:hover {{ background-color: {p['capsuleHoverFill']}; "
                  f"box-shadow: inset 0 0 0 1px {p['capsuleHoverEdge']}; }}",
                  f"windowcontrols:hover:active {{ background-color: {p['capsulePressedFill']}; }}",
                  f"{FOCUSED}, {', '.join(FOCUS_ELSEWHERE)} {{ outline-color: {p['focusRing']}; }}",
                  f"link, button.link, link:visited, button.link:visited {{ color: {p['link']}; }}"]
        return "".join(indent + line + "\n" for line in lines)

    p = light
    h, b, pad, gap, radius, glyph, inset = (p["capsuleHeight"], p["capsuleButton"], p["capsulePadding"], p["capsuleGap"],
                                            p["capsuleRadius"], p["capsuleGlyph"], p["capsuleInset"])
    margin = (GTK_BAR_HEIGHT - h) // 2
    return (f"/* GENERATED by ui/tools/gen-gtk-themes.py from ui/tokens/tokens.json (owner decision Q-26). Do not edit.\n"
            f"   The libadwaita sheet of the Grassfield {name} accent: the session links ~/.config/gtk-4.0/gtk.css to it while the\n"
            f"   Grassfield session runs (packaging/bin/grassfield-portal-config, apps/portal-settings). */\n"
            f"{colours(light, '')}"
            f"@media (prefers-color-scheme: dark) {{\n{colours(dark, '  ')}}}\n"
            f":root {{ --window-radius: {p['radiusWindow']}px; }}\n"
            f"/* The accent as text: libadwaita 1.6 and later derive it from the accent's fill and read no accent_color */\n"
            f":root {{ --accent-color: @accent_color; }}\n"
            f"/* The horizon line, where libadwaita draws a thin mark in the accent's fill; its own colours over a picture or for an\n"
            f"   error stay */\n"
            f":root {{ --grassfield-line: @grassfield_accent_line; }}\n"
            f"{', '.join(OWN_FILLS)} {{ --grassfield-line: var(--accent-bg-color); }}\n"
            f"{', '.join(LINE_MARKS)} {{ --accent-bg-color: var(--grassfield-line); }}\n"
            f"{', '.join(SOFT_MARKS)} {{ background: var(--grassfield-line); }}\n"
            f"/* A window that fills the display has square corners (libadwaita's own rule, which the line above would outweigh) */\n"
            f"window.maximized, window.fullscreen {{ --window-radius: 0px; }}\n"
            f"/* libadwaita's header bar takes GTK's metrics (its content {GTK_BAR_HEIGHT} px high, no padding above and below), so\n"
            f"   that the capsule keeps its height in libadwaita and in plain GTK 4 apps alike */\n"
            f"headerbar:not(.default-decoration) {{ min-height: {GTK_BAR_HEIGHT}px; }}\n"
            f"headerbar:not(.default-decoration) > windowhandle > box {{ padding-top: 0; padding-bottom: 0; }}\n"
            f"button:not(.pill):not(.circular), entry, spinbutton, dropdown > button, splitbutton > button, "
            f"menubutton > button:not(.pill):not(.circular) {{ border-radius: {p['radiusControl']}px; }}\n"
            f"selection, text > selection:focus-within, label > selection {{ color: @accent_fg_color; background-color: @accent_bg_color; }}\n"
            f"/* A window that is not active selects in inactiveSelection (R-4.1.8; UI audit of 2026-12-12, A3) */\n"
            f"window:backdrop row:selected, window:backdrop listview > row:selected, window:backdrop gridview > child:selected, "
            f"window:backdrop columnview > listview > row:selected, window:backdrop flowbox > flowboxchild:selected "
            f"{{ color: @window_fg_color; background-color: @grassfield_inactive_selection; }}\n"
            f".card, list.boxed-list, list.content, .boxed-list, preferencesgroup .card {{ border-radius: {p['radiusGroup']}px; }}\n"
            f"popover > contents {{ border-radius: {p['radiusPopover']}px; }}\n"
            f"popover.menu > contents {{ border-radius: {p['radiusMenu']}px; padding: {p['menuPadding']}px; }}\n"
            f"popover.menu modelbutton {{ border-radius: {p['radiusHighlight']}px; min-height: {p['menuRow']}px; }}\n"
            f"popover.menu modelbutton:hover, popover.menu modelbutton:selected {{ color: @accent_fg_color; background-color: @accent_bg_color; }}\n"
            f"dialog.alert sheet, dialog.alert > sheet, window.dialog.message {{ border-radius: {p['radiusAlert']}px; }}\n"
            f"{sheet_controls_css(tokens, light, dark)}"
            f"/* Focus ring (R-8.3): on the widget that has the keyboard, it alone */\n"
            f"{FOCUSED} {{ outline-style: solid; outline-width: {p['focusWidth']}px; outline-offset: {p['focusGap']}px; }}\n"
            f"/* Capsule (window.* tokens; cahier des charges R-4.1) */\n"
            f"windowcontrols {{ min-height: {h - 2 * pad}px; padding: {pad}px; border-spacing: {gap}px; border-radius: {radius}px; "
            f"margin-top: {margin}px; margin-bottom: {margin}px; }}\n"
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
                p = palette(tokens, name, dark)
                files = {"index.theme": index_theme(name, dark, hc),
                         "gtk-3.0/gtk.css": gtk3_css(name, dark, hc, p, tokens),
                         "gtk-4.0/gtk.css": gtk4_css(name, dark, hc, p, tokens)}
                files.update({f"gtk-3.0/{rel}": svg for rel, svg in gtk3_assets(tokens, p).items()})
                for filename, (want_dark, want_hc) in GTK3_VARIANTS.items():
                    target = theme_name(name, want_dark, hc if want_hc is None else want_hc)
                    files[f"gtk-3.0/{filename}"] = variant_css(3, name, dark, hc, filename, target)
                for filename, (want_dark, want_hc) in GTK4_VARIANTS.items():
                    files[f"gtk-4.0/{filename}"] = variant_css(4, name, dark, hc, filename, theme_name(name, want_dark, want_hc))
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
