#!/usr/bin/env python3
"""The generated GTK themes (ui/tools/gen-gtk-themes.py, ADR-0035 D-8): one per accent of Accent.js, appearance and Increase
Contrast (36), each with its GTK 3 and GTK 4 stylesheet and every variant file GTK looks for (GTK 4: gtk-dark.css, gtk-hc.css,
gtk-hc-dark.css; GTK 3: gtk-dark.css), each importing the theme of the same accent that the variant asks for; every theme name the
Settings portal backend can publish exists
(apps/portal-settings/src/PaletteTokens.hpp); each stylesheet imports GTK's built-in theme of its appearance and contrast from
the library's resources and copies none of it; no colour function (the owner's GTK 4.22 must read them as GTK 4.24 does); the colour pairs hold their
contrast (WCAG 2.x): selected and highlighted text 4.5:1; links 4.5:1, the focus ring and the thin marks 3:1 against the
Grassfield window and GTK's own window and view backgrounds, except the light yellow accent's thin marks (1.86:1 on GTK's
window, 1.97:1 under high contrast since the warm neutrals of 2026-10-30, 2.0:1 on the shell's: the shell's own yellow,
pinned, not hidden) and, since the owner's choice B of 2026-10-30 (ADR-0040 step 1c: a light green), the light green accent's
(2.32:1 and 2.46:1, pinned). The capsule's symbols are the shared symbol geometry (window.capsuleGlyph*), the focus ring is
control.focusOutline wide at control.focusGap (R-8.3), each stylesheet holds only properties its GTK version reads (GTK 3 printed
70 parse errors in every GTK 3 and Qt process), no generated file says "macOS", and the libadwaita sheet of each accent (owner
decision Q-26) holds both appearances, its accent text at 4.5:1 or more (A2).
The icon theme's window-*-symbolic are the generator's, filled, in the theme's first layer. The rendering itself is
tests/integration/gtk_themes.sh.
"""
import base64
import importlib.util
import math
import pathlib
import re
import struct
import sys
import tempfile
import xml.etree.ElementTree as ET
import zlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("gen_gtk_themes", ROOT / "ui" / "tools" / "gen-gtk-themes.py")
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)


def read_png(data):
    """(width, height, [(red, green, blue, alpha)] row by row) of a PNG the generator writes: eight bits, RGBA, no filter."""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    at, chunks = 8, {}
    while at < len(data):
        size, name = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if struct.unpack(">I", data[at + 8 + size:at + 12 + size])[0] != zlib.crc32(name + body):
            raise ValueError("checksum of " + name.decode())
        chunks[name] = body
        at += 12 + size
    width, height, *kind = struct.unpack(">IIBBBBB", chunks[b"IHDR"])
    raw, line = zlib.decompress(chunks[b"IDAT"]), 1 + 4 * width
    if kind != [8, 6, 0, 0, 0] or len(raw) != line * height or any(raw[y * line] for y in range(height)):
        raise ValueError("another kind of PNG")
    return width, height, [tuple(raw[y * line + 1 + 4 * x:y * line + 5 + 4 * x]) for y in range(height) for x in range(width)]


def png_inks(css):
    """The colours of the PNG images of a stylesheet, as #RRGGBB."""
    inks = set()
    for data in set(re.findall(r'url\("data:image/png;base64,([^"]*)"\)', css)):
        inks |= {"#%02X%02X%02X" % px[:3] for px in read_png(base64.b64decode(data, validate=True))[2] if px[3]}
    return inks


failures = 0


def check(ok, desc):
    global failures
    print(("PASS: " if ok else "FAIL: ") + desc)
    if not ok:
        failures += 1


def specificity(selector):
    """(ids, classes + pseudo-classes, types) of a compound selector chain; :not(x) counts as x."""
    flat = re.sub(r":not\(([^)]*)\)", r"\1", selector)
    ids = len(re.findall(r"#[\w-]+", flat))
    classes = len(re.findall(r"\.[\w-]+|:[\w-]+|\[[^\]]*\]", flat))
    types = len(re.findall(r"(?:^|[\s>+~])([a-zA-Z][\w-]*)", flat))
    return (ids, classes, types)


def needed_specificity(version, selector):
    """What GTK's own stylesheets put against a capsule button: GTK 3 Adwaita `button.titlebutton:not(.appmenu)` (0,2,1) and, in a
    default decoration, `.default-decoration.titlebar:not(headerbar) button.titlebutton` (0,3,2); GTK 4 Default
    `button.image-button` (0,1,1), `windowcontrols button:hover > image` (0,1,3), `windowcontrols button > image` (0,0,3) and, in
    a header bar, `headerbar windowcontrols.end > button:last-child` (0,2,3). A selector at or above the figure wins (a tie by
    order)."""
    if version == 3:
        return (0, 3, 2) if ".default-decoration" in selector else (0, 2, 1)
    if selector.startswith("headerbar "):
        return (0, 2, 3)
    return (0, 1, 3) if selector.rstrip().endswith("> image") else (0, 1, 1)


tokens = gen.load()
names = [name for name, _ in gen.themes(tokens)]
check(len(names) == 36 and len(set(names)) == 36, f"36 distinct themes [{len(names)}]")
header = (ROOT / "apps" / "portal-settings" / "src" / "PaletteTokens.hpp").read_text()
published = re.findall(r'\{"([a-z]+)", 0x', header)
expected = [f"Grassfield-{n}{hc}{dark}" for n in published for hc in ("", "-hc") for dark in ("", "-dark")]
check(sorted(expected) == sorted(names), f"every theme the portal backend publishes exists, and only those [{len(published)} accents]")

# A dark theme stays dark in each: GTK 4.20 to 4.22 ask for gtk-hc.css in the dark appearance too (ADR-0130).
VARIANTS4 = {"gtk-dark.css": ("", "-dark"), "gtk-hc.css": ("-hc", ""), "gtk-hc-dark.css": ("-hc", "-dark")}


def without_data_urls(text):
    return re.sub(r'url\("data:[^"]*"\)', 'url("")', text)


with tempfile.TemporaryDirectory() as out:
    gen.main(["gen-gtk-themes.py", out])
    root = pathlib.Path(out)
    files = sorted(str(p.relative_to(out)) for p in root.rglob("*") if p.is_file())
    css = [f for f in files if f.endswith(".css")]
    check(len(css) == 36 * 6 + 9, f"gtk.css and every variant file in each theme, and one libadwaita sheet per accent [{len(css)} files]")
    missing_files = [f"{n}/{f}" for n in names for f in ("index.theme", "gtk-3.0/gtk.css", "gtk-3.0/gtk-dark.css", "gtk-4.0/gtk.css",
                                                           *(f"gtk-4.0/{v}" for v in VARIANTS4)) if not (root / n / f).is_file()]
    check(not missing_files, f"index.theme, GTK 3's gtk.css and gtk-dark.css, GTK 4's gtk.css, gtk-dark.css, gtk-hc.css and "
                             f"gtk-hc-dark.css in every theme {missing_files[:3]}")
    # Each variant file imports the gtk.css of the theme of the same accent that says what the variant asks for (GTK 4.24 falls
    # back to its own Default stylesheet when the file is missing, the audit's blocking finding of 2026-12-09, section 9); GTK 3's
    # dark variant keeps the theme's contrast.
    bad_variant = []
    for name in names:
        accent = name.split("-")[1]
        hc, dark = "-hc" if "-hc" in name else "", "-dark" if name.endswith("-dark") else ""
        wants = [("4", f, f"Grassfield-{accent}{h}{d or dark}") for f, (h, d) in VARIANTS4.items()] + [("3", "gtk-dark.css", f"Grassfield-{accent}{hc}-dark")]
        for version, filename, target in wants:
            text = (root / name / f"gtk-{version}.0" / filename).read_text()
            imports = re.findall(r'@import url\("([^"]+)"\)', text)
            resolved = (root / name / f"gtk-{version}.0" / imports[0]).resolve() if len(imports) == 1 else None
            if imports != [f"../../{target}/gtk-{version}.0/gtk.css"] or not resolved or not resolved.is_file():
                bad_variant.append(f"{name}/gtk-{version}.0/{filename} {imports}")
    check(not bad_variant, f"every variant file imports the gtk.css of the same accent's theme it asks for, and that file exists {bad_variant[:3]}")
    bad_import, copied, functions = [], [], []
    for name in names:
        for version, path in (("3", "gtk-3.0/gtk.css"), ("4", "gtk-4.0/gtk.css")):
            text = (pathlib.Path(out) / name / path).read_text()
            imports = re.findall(r'@import url\("([^"]+)"\)', text)
            want = (gen.GTK3_IMPORT if version == "3" else gen.GTK4_IMPORT)[name.endswith("-dark"), "-hc" in name]
            if imports != [want] or not want.startswith("resource:///org/gtk/libgtk/theme/"):
                bad_import.append(f"{name} gtk{version}")
            # GTK's own stylesheets are 171 000 characters and more: a copy of one cannot hide under 90 000.
            if "#3584e4" in text.lower() or len(without_data_urls(text)) > 90000:
                copied.append(f"{name} gtk{version}")
            if re.search(r"\b(shade|mix|lighter|darker|alpha|color-mix|hsl|hwb)\(|\bfrom\s+#", text):
                functions.append(f"{name} gtk{version}")
    check(not bad_import, f"each stylesheet imports exactly GTK's own built-in theme for its appearance and contrast {bad_import}")
    hc = [n for n in names if "-hc" in n]
    check(all("HighContrast/" in (pathlib.Path(out) / n / "gtk-3.0/gtk.css").read_text() and
              "Default-hc" in (pathlib.Path(out) / n / "gtk-4.0/gtk.css").read_text() for n in hc) and len(hc) == 18,
          f"the -hc themes import GTK's high-contrast stylesheets [{len(hc)}]")
    check(not copied, f"no stylesheet carries GTK's accent or a copy of GTK's theme (small, own rules only) {copied}")
    check(not functions, f"no colour function in any stylesheet {functions}")
    # The warm grounds (ADR-0040, the owner's warm neutrals of 2026-10-30): every theme but -hc lays the appearance's window,
    # view and title bar colours and its text colour, from the tokens, in both GTK versions; -hc keeps GTK's own grounds.
    missing, hc_grounds = [], []
    for name in names:
        hc_theme, dark = "-hc" in name, name.endswith("-dark")
        p = gen.palette(tokens, name.split("-")[1], dark)
        for path in ("gtk-3.0/gtk.css", "gtk-4.0/gtk.css"):
            text = (pathlib.Path(out) / name / path).read_text()
            if not all(p[k] in text for k in ("groundWindow", "groundView", "groundCard", "groundTitlebar", "ink")):
                missing.append(f"{name} {path}")
            # Increase Contrast keeps the grounds and the widgets, with an edge on what has none (owner decision Q-196).
            edge = gen.surface_colours(tokens, gen.palette(tokens, name.split("-")[1], dark, hc_theme), hc_theme)["edge"]
            if "/* Widgets from the tokens" not in text or (edge == "transparent") == hc_theme or edge not in text:
                hc_grounds.append(f"{name} {path}")
    # Owner decision Q-48 and the UI audit of 2026-12-12 (C4, A2): every theme, -hc included, lays the Grassfield grounds: the
    # window and views on windowBackground, cards and popovers on groupFill.
    check(not missing, f"every theme lays the warm grounds and text from the tokens, -hc included {missing}")
    check(not hc_grounds, f"every theme draws the fields, buttons and menus from the tokens, the -hc ones with an edge {hc_grounds[:3]}")
    windows = [n for n in names if gen.palette(tokens, n.split("-")[1], n.endswith("-dark"))["groundWindow"]
               != gen.palette(tokens, n.split("-")[1], n.endswith("-dark"))["window"]]
    check(not windows, f"the window ground is the Grassfield apps' windowBackground (Q-48) {windows}")

# The backgrounds the marks are drawn on: the Grassfield window (the shell's) and GTK's own window and view backgrounds under
# each stylesheet (theme_bg_color, theme_base_color of GTK 3.24.52 and GTK 4.24.1: the same in both versions).
GTK_BACKGROUNDS = {(False, False): ["#f6f5f4", "#ffffff"], (True, False): ["#353535", "#2d2d2d"],
                   (False, True): ["#fdfdfc", "#ffffff"], (True, True): ["#303030", "#2d2d2d"]}
low = []
worst = {}
for name in gen.accent_names(tokens):
    for hc in (False, True):
        for dark in (False, True):
            p = gen.palette(tokens, name, dark)
            theme = gen.theme_name(name, dark, hc)
            grounds = [p["window"]] + ([] if hc else [p["groundWindow"], p["groundView"]]) + GTK_BACKGROUNDS[dark, hc]
            on = lambda colour: min(gen.contrast(colour, g) for g in grounds)  # noqa: E731
            pairs = [("selection", gen.contrast(p["selection"], p["selectionText"]), 4.5),
                     ("highlight", gen.contrast(p["highlight"], p["highlightText"]), 4.5),
                     ("link", on(p["link"]), 4.5),
                     ("focus", on(p["focus"]), 3.0),
                     ("thin marks", on(p["accentLine"]), 3.0)]
            low += [f"{theme} {what} {ratio:.2f} < {need}" for what, ratio, need in pairs if ratio < need]
            worst[theme] = on(p["accentLine"])
check(not low, f"colour pairs hold their contrast on the Grassfield window and GTK's backgrounds {low}")
# The ring is checked at its solid colour: it must be drawn so (control.focusOutlineOpacity, the shell's opaque ring).
rings = {gen.palette(tokens, n, d)["focusRing"] for n in gen.accent_names(tokens) for d in (False, True)}
check(gen.value(tokens["control"]["focusOutlineOpacity"]) == 1.0 and all(r.endswith(", 1.0)") for r in rings),
      f"the GTK 4 focus ring is drawn opaque, the colour its contrast is checked at [{sorted(rings)[:2]}...]")
# The thin marks (progress bars, sliders, level bars) are the shell's horizon line (docs/design-system.md section
# 12.22, Q-53; GF-RQ-103): Accent.js apply()'s accentLine, a shade of its own for the light yellow and green, never those accents
# themselves (1.91:1 and 2.33:1 until 29 December 2026).
colours = tokens["color"]
shell_line = {(name, dark): gen.value(colours["dark" if dark else "light"]["accentLine"]) if name == "multicolor"
              else gen.value(colours["accentInkLight"][name]) if not dark and name in colours["accentInkLight"]
              else gen.value(colours["accentDark" if dark else "accentLight"][name])
              for name in gen.accent_names(tokens) for dark in (False, True)}
lines = [f"{name} {'dark' if dark else 'light'}" for (name, dark), want in shell_line.items()
         if gen.palette(tokens, name, dark)["accentLine"] != want]
check(not lines, f"the thin marks are the shell's horizon line, accentLine {lines}")
check(min(worst["Grassfield-yellow"], worst["Grassfield-green"]) >= 4.5,
      f"the light yellow and green thin marks hold their shade's contrast on GTK's window "
      f"[{worst['Grassfield-yellow']:.2f}, {worst['Grassfield-green']:.2f}]")
for name in ("yellow", "green"):
    p = gen.palette(tokens, name, False)
    check(p["focus"] == p["text"], f"the light {name} accent: its focus ring is the text colour (Accent.js focusRing)")
with tempfile.TemporaryDirectory() as out:
    gen.main(["gen-gtk-themes.py", out])
    drawn = []
    for name in names:
        p = gen.palette(tokens, name.split("-")[1], name.endswith("-dark"))
        for path in ("gtk-3.0/gtk.css", "gtk-4.0/gtk.css"):
            text = (pathlib.Path(out) / name / path).read_text()
            block = text[text.index("/* Progress bars, sliders and level bars */"):text.index("/* Menu items under the pointer")]
            if block.count(p["accentLine"]) < 2 or (p["accentLine"] != p["accent"] and p["focus"] != p["accent"] and p["accent"] in block):
                drawn.append(f"{name} {path}")
    check(not drawn, f"every theme draws its progress bars, sliders and level bars in accentLine {drawn[:3]}")

# The capsule (cahier des charges R-4.1; ADR-0068 lot 2): every theme, -hc and dark included, styles the title buttons of GTK 3's
# header bars and GTK 4's window controls as the capsule of the compositor plugin and the apps, from the window.* tokens: the box
# that holds them is the capsule, the buttons are 22 px circles with the ink's symbols, Terre and the accent under the pointer,
# dimmed symbols in the backdrop. Never three coloured discs (R-4.1.1): the old light colours appear in no theme.
with tempfile.TemporaryDirectory() as out:
    gen.main(["gen-gtk-themes.py", out])
    w = tokens["window"]
    miss, shape, low_spec, lights = [], [], [], []
    for name in names:
        dark = name.endswith("-dark")
        p = gen.palette(tokens, name.split("-")[1], dark)
        for path, version in (("gtk-3.0/gtk.css", 3), ("gtk-4.0/gtk.css", 4)):
            text = (pathlib.Path(out) / name / path).read_text()
            # The symbols' colours: GTK 3's in the theme's files, GTK 4's in its data: URLs.
            drawn = text + " ".join(sorted(png_inks(text))) + "".join(f.read_text() for f in (pathlib.Path(out) / name / "gtk-3.0").rglob("*.svg"))
            upper = drawn.upper()
            want = [gen.value(w["closeColor"]).upper(), gen.value(w["capsuleCloseGlyph"]).upper(), p["capsuleAccent"].upper(),
                    p["capsuleAccentInk"].upper()]
            if not all(c in upper for c in want):
                miss.append(f"{name} gtk{version}")
            for old in ("#E83A52", "#E6C619", "#2DC47A"):
                if old in upper:
                    lights.append(f"{name} gtk{version} {old}")
            block = text[text.index("/* Capsule"):text.index("@define-color theme_selected_bg_color")]
            glyph = gen.value(w["capsuleGlyphSize"])
            needs = [f"border-radius: {gen.value(w['capsuleRadius'])}px", f"min-width: {gen.value(w['capsuleButtonSize'])}px",
                     f"background-size: {glyph}px {glyph}px", "opacity: 0;", "-gtk-scaled(url(",
                     f"min-height: {gen.value(w['capsuleHeight']) - 2 * gen.value(w['capsulePadding'])}px; "
                     f"padding: {gen.value(w['capsulePadding'])}px", p["capsuleClosePressed"], p["capsuleAccentPressed"]]
            if version == 3:
                needs += ["headerbar button.titlebutton.close", ".default-decoration.titlebar button.titlebutton.minimize",
                          "button.titlebutton.maximize:backdrop", "button.titlebutton.close:hover:active", "headerbar box.left",
                          'url("assets/close-hover.svg")', 'url("assets/maximize-backdrop@2.svg")',
                          # The spacing the bar adds, taken back on each button and not between two (Chrome reads one button's
                          # margins alone, A3-38), and given back by the box.
                          "margin: 0 -2px 0 -3px;", "headerbar box.right separator.titlebutton { min-width: 0; margin: 0;",
                          "headerbar box.left button.titlebutton.maximize:not(:last-child) { margin-right: -8px;",
                          "headerbar box.right button.titlebutton.close:not(:first-child) { margin-left: -9px;",
                          "padding: 2px 4px 2px 5px;" if gen.value(w["capsulePadding"]) == 2 else "padding: "]
                if re.search(r"titlebutton \+ button.titlebutton", text):
                    shape.append(f"{name} gtk3: a margin between two title buttons, which Chrome never sees")
                # GTK 3 never sets :hover on the box that holds the buttons (measured in nested, Evince): no state may wait for it.
                if "box:hover" in text or "box.left:hover" in text:
                    shape.append(f"{name} gtk3 hangs a state on the box's hover")
            else:
                needs += ["windowcontrols > button.image-button.close", "windowcontrols > button.image-button.minimize > image",
                          "headerbar windowcontrols > button.image-button.maximize:backdrop", "windowcontrols:hover {",
                          f"-gtk-icon-size: {glyph}px", 'url("data:image/png;base64,', p["capsuleHoverFill"],
                          "headerbar windowcontrols.end {"]
            if not all(n in text for n in needs):
                shape.append(f"{name} gtk{version}: " + ", ".join(n for n in needs if n not in text)[:120])
            # Specificity: each rule outranks GTK's own that reaches the same node (read from GTK 3.24.52 Adwaita and GTK 4.24.1
            # Default): a tie is won by the later rule, ours come after the @import.
            if text.index("@import") > text.index("/* Capsule"):
                shape.append(f"{name} gtk{version} capsule before the import")
            for sels, _body in re.findall(r"([^{}]+)\{([^}]*)\}", block):
                for sel in (s.strip() for s in sels.split(",")):
                    if "button" not in sel:
                        continue
                    want = needed_specificity(version, sel)
                    if specificity(sel) < want:
                        low_spec.append(f"{name} gtk{version} {sel} {specificity(sel)} < {want}")
    check(not miss, f"every theme draws the capsule's Terre, white, accent and accent text from the tokens {miss[:3]}")
    check(not lights, f"no theme draws the retired light colours (R-4.1.1) {lights[:3]}")
    check(not shape, f"every theme styles the capsule (GTK 3: header bar and .default-decoration boxes, per-button states, never the "
                     f"box's hover; GTK 4: windowcontrols with its hover) with backdrop and hover, after the import {shape[:3]}")
    check(not low_spec, f"every button rule outranks the GTK rule that reaches the same node (Default's .image-button, Adwaita's "
                        f"default-decoration rule) {low_spec[:3]}")
    capsule = {n: re.search(r"\nwindowcontrols \{[^}]*\}", (pathlib.Path(out) / n / "gtk-4.0/gtk.css").read_text()) for n in names}
    hc_ring = [n for n in names if not capsule[n] or ("-hc" in n) != ("inset 0 0 0 2px" in capsule[n].group())]
    check(not hc_ring, f"only the -hc themes double the capsule's outline in the ink {hc_ring}")
# The white symbol on Terre holds 4.5:1 (R-4.1.3: 6.1:1).
close_ratio = gen.contrast(gen.value(tokens["window"]["closeColor"]), gen.value(tokens["window"]["capsuleCloseGlyph"]))
check(close_ratio >= 4.5, f"the white symbol on Terre holds 4.5:1 [{close_ratio:.2f}]")

# The text on the warm grounds (window, views, header bars): 7:1 or more in both appearances, as the shell's text.
low_text = []
for dark in (False, True):
    p = gen.palette(tokens, "multicolor", dark)
    for ground in ("groundWindow", "groundView", "groundTitlebar"):
        ratio = gen.contrast(p["ink"], p[ground])
        if ratio < 7.0:
            low_text.append(f"{'dark' if dark else 'light'} {ground} {ratio:.2f}")
check(not low_text, f"the text holds 7:1 on every warm ground {low_text}")

# The capsule's symbols (R-4.1.3, R-4.1.7; docs/design-system.md section 12.3): the shared geometry of WindowGlyph.qml and the
# plugin's glyphMask, from window.capsuleGlyph*: in the box the cross spans capsuleCloseSpan, the bar capsuleMinimizeSpan, the
# square's centre line capsuleZoomSpan (on the device grid of each scale) with a capsuleZoomRadius corner, one stroke; the colour
# of each state (ink, the ink at capsuleInactiveGlyphOpacity in the backdrop, white on Terre, the accent's text colour on the
# accent).
w = tokens["window"]
box, stroke = gen.value(w["capsuleGlyphSize"]), gen.value(w["capsuleGlyphStroke"])
bad_symbol = []
p = gen.palette(tokens, "blue", True)
for kind in gen.SYMBOLS:
    for state in gen.STATES:
        colour, alpha = gen.symbol_colour(p, kind, state)
        for scale in (1, 2):
            svg = ET.fromstring(gen.symbol_svg(tokens, kind, colour, alpha, scale))
            g = svg[0]
            if svg.get("viewBox") != f"0 0 {gen.num(box)} {gen.num(box)}" or svg.get("width") != gen.num(box * scale):
                bad_symbol.append(f"{kind} {state} @{scale} box")
            if g.get("stroke") != colour or float(g.get("stroke-width")) != stroke or float(g.get("stroke-opacity", 1)) != alpha:
                bad_symbol.append(f"{kind} {state} @{scale} stroke {g.attrib}")
            shape = g[0]
            numbers = [float(n) for n in re.findall(r"-?\d+(?:\.\d+)?", shape.get("d", ""))]
            if kind == "close":
                span = numbers[2] - numbers[0]
                if abs(span - gen.value(w["capsuleCloseSpan"])) > 1e-6 or abs(numbers[0] + numbers[2] - box) > 1e-6:
                    bad_symbol.append(f"close @{scale} span {span}")
            elif kind == "minimize":
                y = numbers[1]
                if abs(numbers[2] - numbers[0] - gen.value(w["capsuleMinimizeSpan"])) > 1e-6 or (y * scale) % 1 != 0.5:
                    bad_symbol.append(f"minimize @{scale} {numbers}")
            else:
                low, side = float(shape.get("x")), float(shape.get("width"))
                if abs(low + side + low - box) > 1e-6 or abs(side - gen.value(w["capsuleZoomSpan"])) > 1 or (low * scale) % 1 != 0.5 \
                        or float(shape.get("rx")) != gen.value(w["capsuleZoomRadius"]):
                    bad_symbol.append(f"zoom @{scale} x {low} side {side}")
check(not bad_symbol, f"the capsule's symbols are the shared geometry of window.capsuleGlyph*, in each state's colour, on the device "
                      f"grid of 1x and 2x {bad_symbol[:3]}")
# GTK 4's images are the same drawings as PNG (the audit of 2026-12-24, A2a-12: GTK 4 gives each SVG of a sheet to a process of its
# own before an application's first window): the size of each scale, the state's colour in every pixel, as much ink as the strokes
# have surface, the bar's own row of pixels whole; and no sheet of GTK 4 holds an SVG.
bad_png = []
for kind in gen.SYMBOLS:
    for state in gen.STATES:
        colour, alpha = gen.symbol_colour(p, kind, state)
        for scale in (1, 2):
            width, height, pixels = read_png(gen.symbol_png(tokens, kind, colour, alpha, scale))
            _, _, lines, square = gen.symbol_shape(tokens, kind, scale)
            if square:
                _, side, corner = square
                surface = (4 * (side - 2 * corner) + 2 * math.pi * corner) * stroke
            else:
                surface = sum(math.hypot(x2 - x1, y2 - y1) * stroke + math.pi * stroke ** 2 / 4 for x1, y1, x2, y2 in lines)
                surface -= stroke ** 2 if len(lines) == 2 else 0
            drawn = sum(px[3] for px in pixels) / 255 / alpha / scale ** 2
            if (width, height) != (box * scale, box * scale) or {"#%02X%02X%02X" % px[:3] for px in pixels if px[3]} != {colour.upper()}:
                bad_png.append(f"{kind} {state} @{scale} {width}x{height}")
            if abs(drawn / surface - 1) > 0.03:
                bad_png.append(f"{kind} {state} @{scale} ink {drawn:.2f} for {surface:.2f}")
            if kind == "minimize" and max(px[3] for px in pixels) != round(255 * alpha):
                bad_png.append(f"minimize {state} @{scale} blurred")
check(not bad_png, f"GTK 4's symbols are the same drawings as PNG, sharp at 1x and 2x, in each state's colour {bad_png[:3]}")
inactive = gen.symbol_colour(p, "close", "backdrop")
check(gen.symbol_colour(p, "close", "hover")[0] == gen.value(w["capsuleCloseGlyph"]) and
      gen.symbol_colour(p, "minimize", "hover")[0] == p["capsuleAccentInk"] and
      inactive == (p["capsuleInk"], gen.value(w["capsuleInactiveGlyphOpacity"])),
      f"the symbols are white on Terre, the accent's text colour on the accent, the ink at {inactive[1]} in the backdrop")

# The shapes of the controls (docs/design-system.md sections 12.7 and 12.22), without a display; tests/integration/gtk_controls.sh measures
# them drawn. The marks are the symbols the apps' CheckBox draws, read from their files, and RadioButton's dot.
bad_mark = []
mark_side, mark_inset, mark_scale = gen.mark_box(tokens)
size = {name: gen.value(token) for name, token in tokens["control"].items()}


def polygon_surface(points):
    return sum(x1 * y2 - x2 * y1 for (x1, y1), (x2, y2) in zip(points, points[1:] + points[:1])) / 2


if (mark_side, mark_inset) != (size["checkBoxSize"] - 2 * size["borderWidth"], size["checkMarkInset"] - size["borderWidth"]):
    bad_mark.append(f"box {mark_side}, inset {mark_inset}")
for name in gen.MARKS:
    path = gen.mark_path(tokens, name)
    if name != "dot" and f'd="{path}"' not in (ROOT / "branding" / "icons" / "symbolic" / "16" / f"{name}.svg").read_text():
        bad_mark.append(f"{name} is not the symbol's outline")
    surface = abs(sum(polygon_surface(shape) for shape in gen.outline(path))) * mark_scale ** 2
    for scale in (1, 2):
        side, _, pixels = read_png(gen.mark_png(tokens, name, "#F8F5F0", scale))
        drawn = sum(px[3] for px in pixels) / 255 / scale ** 2
        if side != mark_side * scale or {px[:3] for px in pixels if px[3]} != {(0xF8, 0xF5, 0xF0)} or abs(drawn / surface - 1) > 0.03:
            bad_mark.append(f"{name} @{scale}: {side} px, ink {drawn:.2f} for {surface:.2f}")
        svg = ET.fromstring(gen.mark_svg(tokens, name, "#F8F5F0", 0.5, scale))
        if svg[0].get("d") != path or svg[0].get("fill") != "#F8F5F0" or svg[0].get("fill-opacity") != "0.5":
            bad_mark.append(f"{name} @{scale} svg")
dot_surface = math.pi * (gen.check_dot(size["checkBoxSize"]) / 2) ** 2
if abs(abs(polygon_surface(gen.outline(gen.mark_path(tokens, "dot"))[0])) * mark_scale ** 2 / dot_surface - 1) > 0.01:
    bad_mark.append("the dot is not a disc of a third of the box")
check(not bad_mark, f"the marks of the check boxes are the apps' symbols, as SVG for GTK 3 and PNG for GTK 4, sharp at 1x and 2x {bad_mark[:3]}")

# A2 (3:1 for a glyph, an edge, a knob): what tells on from off, in every accent and both appearances, on the three grounds of a window.
low_shape = []


def over(ground, colour):
    """An rgba() of the generator laid on a ground, as #RRGGBB."""
    r, g, b, a = (float(n) for n in re.findall(r"[\d.]+", colour))
    return gen.mix(ground, "#%02X%02X%02X" % (int(r), int(g), int(b)), a)


for accent, dark, hc in ((accent, dark, hc) for accent in gen.accent_names(tokens) for dark in (False, True) for hc in (False, True)):
    p = gen.palette(tokens, accent, dark)
    c, case = gen.control_colours(tokens, p, hc), f"{accent} dark={dark} hc={hc}"
    for ground in (p["groundWindow"], p["groundCard"], p["groundTitlebar"]):
        low_shape += [f"{case} {what} {ratio:.2f}" for what, ratio in
                      (("edge of what is off", gen.contrast(over(ground, c["offEdge"]), ground)), ("line", gen.contrast(c["line"], ground))) if ratio < 3]
    # A knob that holds less on its fill is outlined in the mark's colour (control.knobMinContrast); Increase Contrast outlines every knob.
    for where, fill, outline in (("theme", p["selection"], c["knobOnEdge"]), ("sheet", p["selection"], gen.sheet_knob(tokens, p)["knobOnEdge"])):
        seen = [p["knob"]] + ([over(fill, outline) if outline.startswith("rgba") else outline] if outline else [])
        if max(gen.contrast(colour, fill) for colour in seen) < 3 or (hc and where == "theme" and len(seen) == 1):
            low_shape.append(f"{case} {where} knob")
    low_shape += [f"{case} mark" for mark, fill in ((c["mark"], p["selection"]), (p["ink"], over(p["groundWindow"], gen.surface_colours(tokens, p, hc)["idle"]))) if gen.contrast(mark, fill) < 3]
check(not low_shape, f"the edge of what is off, the line, the knob and the marks hold 3:1 in every accent and appearance, with Increase Contrast too (A2) {low_shape[:3]}")

# A2 (4.5:1 for a text): what the other widgets write, on what they write it, over the grounds of a window.
low_text = []


def laid(ground, *colours):
    """The colour seen when `colours` lie one over the other on a ground."""
    for colour in colours:
        ground = over(ground, colour) if colour.startswith("rgba") else colour
    return ground


for accent, dark, hc in ((accent, dark, hc) for accent in gen.accent_names(tokens) for dark in (False, True) for hc in (False, True)):
    p = gen.palette(tokens, accent, dark, hc)
    c = gen.surface_colours(tokens, p, hc)
    pairs = [("on a field", c["fieldText"], c["field"]), ("selected", c["onText"], c["on"]), ("highlighted", c["highlightText"], c["highlight"]),
             ("selected in a window behind", c["ink"], c["off"]), ("on a red fill", p["destructiveText"], p["destructive"]),
             ("on a yellow fill", p["warnFillText"], p["warnFill"]), ("on a green fill", p["doneFillText"], p["doneFill"])]
    for where in ("ground", "card", "bar"):
        ground = c[where]
        pairs += [(f"{what} over the {where}", colour, laid(ground, *below)) for what, colour, below in
                  (("a button", c["ink"], (c["fill"],)), ("a button under the pointer", c["ink"], (c["fill"], c["hover"])),
                   ("a pressed button", c["ink"], (c["fill"], c["pressed"])), ("a button that destroys", c["danger"], (c["fill"],)),
                   ("a button that destroys, under the pointer", c["danger"], (c["fill"], c["hover"])), ("a button of a bar", c["ink"], (c["capsule"],)),
                   ("a pressed button of a bar", c["ink"], (c["capsule"], c["pressed"])), ("a field of a bar", c["ink"], (c["well"],)),
                   ("a tab", c["tabText"], (c["track"],)), ("a tab under the pointer", c["tabText"], (c["track"], c["tabHover"])), ("the current tab", c["ink"], (c["track"], c["tab"])), ("the chosen segment", c["ink"], (c["fill"], c["pill"])),
                   ("a softer text", c["soft"], ()), ("what failed", c["danger"], ()), ("what warns", c["warnInk"], ()), ("what is done", c["doneInk"], ()),
                   ("a message that warns", c["ink"], (c["warned"],)), ("a message of a failure", c["ink"], (c["failed"],)))]
    low_text += [f"{accent} dark={dark} hc={hc} {what} {gen.contrast(colour, ground):.2f}" for what, colour, ground in pairs if gen.contrast(colour, ground) < 4.5]
check(not low_text, f"every text of the buttons, fields, tabs, lists and messages holds 4.5:1 in every accent and appearance, with Increase Contrast too (A2) {low_text[:6]}")

# Each stylesheet holds only what its GTK version reads (GTK 3.24.52 printed 70 parse errors in every GTK 3 and Qt process for
# border-spacing and -gtk-icon-size); GTK 3 reads no data: URL (measured: the image is dropped without a word), so its symbols
# are files of the theme, every one present.
GTK4_ONLY = ("border-spacing", "-gtk-icon-size", "-gtk-icon-filter", "-gtk-icon-weight")
GTK3_ONLY = ("-gtk-outline-radius", "-gtk-icon-effect", "-GtkWidget-", "-gtk-icon-theme")
wrong_props = []
with tempfile.TemporaryDirectory() as out:
    gen.main(["gen-gtk-themes.py", out])
    root = pathlib.Path(out)
    for name in names:
        g3 = (root / name / "gtk-3.0" / "gtk.css").read_text()
        g4 = (root / name / "gtk-4.0" / "gtk.css").read_text()
        wrong_props += [f"{name} gtk3 {x}" for x in GTK4_ONLY if x in g3] + [f"{name} gtk4 {x}" for x in GTK3_ONLY if x in g4]
        wrong_props += [f"{name} gtk4 compound :not()" for _ in re.findall(r":not\([^)]*[.:#][^)]*[.:#][^)]*\)", g4)]
        if "data:" in g3:
            wrong_props.append(f"{name} gtk3 data: URL")
        for sheet in (root / name / "gtk-4.0").glob("*.css"):
            if "svg" in sheet.read_text().lower():
                wrong_props.append(f"{name} {sheet.name} holds an SVG")
        for rel in re.findall(r'url\("(assets/[^"]+)"\)', g3):
            if not (root / name / "gtk-3.0" / rel).is_file():
                wrong_props.append(f"{name} gtk3 missing {rel}")
    check(not wrong_props, f"GTK 3 stylesheets hold no GTK 4 property and no data: URL, GTK 4 ones no GTK 3 property, no SVG and no compound "
                           f":not(), every symbol file is there {wrong_props[:3]}")
    # The focus ring (R-8.3): control.focusOutline wide, control.focusGap off the shape, in both versions, every theme.
    wide, gap = gen.value(tokens["control"]["focusOutline"]), gen.value(tokens["control"]["focusGap"])
    ring = [f"{n} gtk{v}" for n in names for v in (3, 4)
            if f"outline-width: {wide}px; outline-offset: {gap}px" not in (root / n / f"gtk-{v}.0" / "gtk.css").read_text()]
    check(not ring and wide == 3 and gap == 2, f"the focus ring is {wide} px wide, {gap} px off the shape, in every stylesheet {ring[:3]}")
    # Never "as macOS does" (CLAUDE.md section 2): no generated file names macOS, nor does the generator.
    said = [str(f.relative_to(root)) for f in root.rglob("*") if f.is_file() and "macos" in f.read_text().lower()]
    said += ["ui/tools/gen-gtk-themes.py"] if "macos" in (ROOT / "ui" / "tools" / "gen-gtk-themes.py").read_text().lower() else []
    check(not said, f"no generated file and not the generator names macOS {said[:3]}")
    # The widgets from the tokens (docs/design-system.md sections 6.1, 12.6 to 12.9), -hc included: fields, the control, menu and highlight
    # radii, the menu row's highlight in the accent and its text colour, and the current tab as a raised pill on its track.
    radius = tokens["radius"]
    widgets = []
    for name in names:
        p = gen.palette(tokens, name.split("-")[1], name.endswith("-dark"), "-hc" in name)
        c = gen.surface_colours(tokens, p, "-hc" in name)
        for v in (3, 4):
            text = (root / name / f"gtk-{v}.0" / "gtk.css").read_text()
            needs = [p["fieldBg"], f"border-radius: {gen.value(radius['control'])}px", f"border-radius: {gen.value(radius['menu'])}px",
                     f"border-radius: {gen.value(radius['highlight'])}px", f"color: {p['highlightText']}; background-color: {p['highlight']}",
                     p["buttonBg"], p["buttonHover"], c["track"], c["tab"], c["capsule"], c["rim"]]
            widgets += [f"{name} gtk{v} {n}" for n in needs if n not in text]
    check(not widgets, f"fields, buttons, menus and their rows take the tokens in every theme, and so do the tabs and what is in a header bar {widgets[:3]}")
    # The shapes: in every theme and in the sheet, each with its Increase Contrast values (the edge of what is off, the line's track).
    shapes, title = [], "/* The shapes of the controls"
    room = (gen.value(tokens["density"]["minHit"]) - size["toggleHeight"]) / 2
    needs = [f"border: {gen.num(room)}px solid transparent", f"min-width: {size['toggleKnobWidth']}px; min-height: {size['toggleKnobHeight']}px",
             f"min-width: {size['sliderKnobWidth']}px; min-height: {size['sliderKnob']}px", f"border-radius: {size['checkRadius']}px",
             f"min-width: {size['scrollbarWidth']}px; min-height: {size['scrollbarWidth']}px", f"min-height: {gen.value(tokens['horizon']['thickness'])}px"]
    for name in names:
        for v in (3, 4):
            text = (root / name / f"gtk-{v}.0" / "gtk.css").read_text()
            drawn = text.partition(title)[2]
            shapes += [f"{name} gtk{v} {n}" for n in needs if n not in drawn]
            p = gen.palette(tokens, name.removeprefix("Grassfield-").removesuffix("-dark").removesuffix("-hc"), name.endswith("-dark"))
            level = "increaseContrast" if "-hc" in name else "value"
            edge = gen.with_alpha("#FFFFFF" if p["dark"] else "#000000", tokens["control"]["offEdgeOpacity"][level])
            track = gen.with_alpha(p["accentLine"], tokens["horizon"]["trackOpacity"][level])
            shapes += [f"{name} gtk{v} {what}" for what, n in (("edge", f"px {edge};"), ("track", f"background-color: {track};")) if n not in drawn]
    for sheet in root.glob("Grassfield-*/gtk-4.0/libadwaita.css"):
        text = sheet.read_text()
        shapes += [f"{sheet.parent.parent.name} sheet {n}" for n in needs if n not in text.partition(title)[2]]
        more = re.search(r"@media \(prefers-contrast: more\) \{ :root \{([^}]*--grassfield-off-edge[^}]*)\}", text)
        for variable, token in (("off-edge", tokens["control"]["offEdgeOpacity"]), ("track", tokens["horizon"]["trackOpacity"]), ("edge", tokens["material"]["borderOpacity"])):
            if not more or f"--grassfield-{variable}: {gen.percent(token['increaseContrast'])};" not in more.group(1):
                shapes.append(f"{sheet.parent.parent.name} sheet: {variable} with Increase Contrast")
    check(not shapes, f"the controls take their shapes from the tokens in GTK 3, GTK 4 and the libadwaita sheet, -hc included {shapes[:3]}")
    # libadwaita pads its header bar, GTK 4's Default gives the widgets in it their margins: the sheet leaves both as they are (a button
    # stretched over the whole bar once), and the theme says which of them the capsule is in.
    bars = [n for n in names if "--grassfield-bar-padding: 0px;" not in (root / n / "gtk-4.0" / "gtk.css").read_text()]
    bars += [s.parent.parent.name for s in root.glob("Grassfield-*/gtk-4.0/libadwaita.css")
             if re.search(r"windowhandle > box\s*[,{]", s.read_text()) or f"- {gen.ADW_BAR_PADDING})" not in s.read_text()]
    check(not bars, f"the sheet leaves a header bar its own metrics, and fits the capsule to them {bars[:3]}")
    # Where GTK's own selector outranked the theme's, its blue came back: a selected row under the pointer, a selection that has the focus,
    # the edges of GTK 3's high-contrast controls on a selected row. And the progress of a field filled it, over its text.
    blue = []
    for name in names:
        for v in (3, 4):
            text = (root / name / f"gtk-{v}.0" / "gtk.css").read_text()
            wanted = ["row.activatable:selected:hover", "treeview.view:selected:focus"] + (["columnview.view:selected:focus"] if v == 4 else [])
            wanted += [f"row:selected:not(:backdrop) {node}{gen.OWN}" for node in ("switch", "scale", "progressbar")] if v == 3 and "-hc" in name else []
            blue += [f"{name} gtk{v} {selector}" for selector in wanted if selector not in text]
    check(not blue, f"no state of a selected row is left to GTK's blue {blue[:3]}")
    light_field = gen.palette(tokens, "multicolor", False)["fieldBg"]
    check(light_field == gen.value(tokens["color"]["light"]["fieldFill"]), f"the light fields are fieldFill [{light_field}]")

    # On the focused widget alone: in GTK 4 `:focus-visible` matches every widget around it too (audit of 2026-12-24, A3-31: lines
    # across the window, a ring round a whole question); a text view has none (its ring crossed the window above the text). The
    # places where libadwaita itself draws a focus on another widget are only coloured: a rule that names them sets nothing else.
    around, elsewhere = [], set(gen.FOCUS_ELSEWHERE)
    for f in sorted(root.glob("Grassfield-*/gtk-4.0/*.css")):
        css = re.sub(r"/\*.*?\*/", "", f.read_text(), flags=re.S)
        for selector in re.findall(r"(?:^|[},])\s*([^{},]*:focus-visible[^{},]*)", css):
            if selector.strip() in elsewhere:
                continue
            if ":focus:focus-visible" not in selector or ":not(textview)" not in selector:
                around.append(f"{f.parent.parent.name}/{f.name}: {selector.strip()}")
        for selectors, body in re.findall(r"([^{}]*)\{([^{}]*)\}", css):
            if elsewhere & {s.strip() for s in selectors.split(",")} and not re.fullmatch(r"\s*outline-color: [^;]*;\s*", body):
                around.append(f"{f.parent.parent.name}/{f.name}: more than a colour: {body.strip()[:60]}")
    check(not around, f"GTK 4: the focus ring is on the focused widget alone, never a text view {around[:3]}")
    # A libadwaita window that fills the display has square corners: the sheet's own :root radius outweighs libadwaita's rule.
    round_ = [f.parent.parent.name for f in sorted(root.glob("Grassfield-*/gtk-4.0/libadwaita.css"))
              if not re.search(r":root \{ --window-radius: \d+px; \}.*window\.maximized, window\.fullscreen \{ --window-radius: 0px; \}", f.read_text(), re.S)]
    check(not round_, f"libadwaita: square corners in full screen and maximized {round_[:3]}")

    # The libadwaita sheet (owner decision Q-26): one per accent, in the accent's light theme, never naming GTK_THEME; libadwaita's
    # named colours for both appearances (the dark ones under prefers-color-scheme: dark), the accent of each appearance with its
    # text colour at 4.5:1 or more (A2), the accent as text at 4.5:1 or more on the window and view grounds, the radii by role,
    # the focus ring and the capsule.
    sheets, low_sheet = [], []
    for accent in gen.accent_names(tokens):
        path = root / f"Grassfield-{accent}" / "gtk-4.0" / "libadwaita.css"
        if not path.is_file():
            sheets.append(f"{accent}: missing")
            continue
        text = path.read_text()
        light, dark = gen.palette(tokens, accent, False), gen.palette(tokens, accent, True)
        head, _, tail = text.partition("@media (prefers-color-scheme: dark) {")
        darkblock = tail.split("}", 1)[0]
        for where, p in ((head, light), (darkblock, dark)):
            for key, want in (("accent_bg_color", p["selection"]), ("accent_fg_color", p["selectionText"]),
                              ("window_bg_color", p["groundWindow"]), ("view_bg_color", p["groundView"]),
                              ("headerbar_bg_color", p["groundTitlebar"]), ("card_bg_color", p["groundCard"]),
                              ("popover_bg_color", p["groundCard"]), ("grassfield_off", p["inactiveSelection"]),
                              ("accent_color", p["accentInk"]), ("grassfield_accent_line", p["accentLine"])):
                if f"@define-color {key} {want};" not in where:
                    sheets.append(f"{accent} {'dark' if p['dark'] else 'light'} {key}")
            on = gen.contrast(p["selection"], p["selectionText"])
            text_on = min(gen.contrast(p["accentInk"], p["groundWindow"]), gen.contrast(p["accentInk"], p["groundView"]),
                          gen.contrast(p["accentInk"], p["groundCard"]))
            if on < 4.5 or text_on < 4.5:
                low_sheet.append(f"{accent} {'dark' if p['dark'] else 'light'} on accent {on:.2f}, accent text {text_on:.2f}")
        needs = [f"--window-radius: {gen.value(radius['sheet'])}px", f"border-radius: {gen.value(radius['group'])}px",
                 f"border-radius: {gen.value(radius['popover'])}px", f"border-radius: {gen.value(radius['control'])}px",
                 f"outline-width: {wide}px; outline-offset: {gap}px", "windowcontrols > button.close:hover", 'url("data:image/png;base64,',
                 "@media (prefers-contrast: more)"]
        # libadwaita 1.6 and later read no accent_color: its variable is set (GF-RQ-107), and the marks take the line (GF-RQ-103);
        # what libadwaita makes of it is tests/integration/libadwaita_sheet.sh.
        needs += [":root { --accent-color: @accent_color; --destructive-color: @destructive_color; ", ":root { --grassfield-line: var(--theme-accent-line, @grassfield_accent_line); }",
                  "{ --accent-bg-color: var(--grassfield-line); }", "{ --grassfield-line: var(--accent-bg-color); }",
                  "tabbar tab indicator, dnd tab indicator { background: var(--grassfield-line); }"]
        # The focus libadwaita draws on another widget than the focused one takes the ring's colour, in both appearances.
        needs += [f"{', '.join(gen.FOCUS_ELSEWHERE)} {{ outline-color: {gen.from_theme('focusRing', p['focusRing'])}; }}" for p in (light, dark)]
        # An application that forces an appearance: the theme follows its name and the sheet what the application asks for. The sheet takes
        # its colours and images from the theme where there is one (a dark theme's text stood on the sheet's light fields).
        rules = re.sub(r"@define-color[^;]*;|:root \{[^}]*\}|^\.osd [^{]*\{[^}]*\}", "", text, flags=re.M)  # over a picture: dark in both
        for name in names:
            if name.split("-")[1] == accent:
                given = set(re.findall(r"(--theme-[\w-]+):", (root / name / "gtk-4.0" / "gtk.css").read_text()))
                if given != set(re.findall(r"var\((--theme-[\w-]+)", text)):
                    sheets.append(f"{name}: what the theme gives is not what the sheet asks for")
        loose = re.findall(r"(?<!, )@\w+_\w+", rules) + re.findall(r"(?:background|outline|border)[\w-]*color: #\w+", rules)
        sheets += [f"{accent}: {x} is not the theme's to give" for x in loose if x[-7:].upper() not in (gen.value(tokens["color"]["light"][k]).upper() for k in ("knob", "knobPressed"))]
        sheets += [f"{accent} {n}" for n in needs if n not in text]
        if "GTK_THEME" in text:
            sheets.append(f"{accent} names GTK_THEME")
    check(not sheets, f"one libadwaita sheet per accent, both appearances, the radii by role, the focus ring and the capsule {sheets[:3]}")
    check(not low_sheet, f"the libadwaita sheet's text on the accent and accent text hold 4.5:1 (A2) {low_sheet[:3]}")

# The icon theme's title button symbols (lot G): window-close, -minimize, -maximize and -restore -symbolic in
# branding/icons/theme/scalable/actions are what gen-gtk-themes.py --icons writes from the capsule's symbol geometry today, filled
# outlines only (GTK recolours a symbolic icon by its fill; a stroke would keep its colour), in the theme's first layer.
actions = ROOT / "branding" / "icons" / "theme" / "scalable" / "actions"
want = gen.window_icons(gen.load())
stale = [n for n, text in want.items() if not (actions / n).is_file() or (actions / n).read_text() != text]
extra = sorted(p.name for p in actions.glob("*.svg") if p.name not in want)
check(sorted(want) == ["window-close-symbolic.svg", "window-maximize-symbolic.svg", "window-minimize-symbolic.svg",
                       "window-restore-symbolic.svg"] and not stale and not extra,
      f"the icon theme's window-*-symbolic are the generator's (run ui/tools/gen-gtk-themes.py --icons {actions.relative_to(ROOT)}) "
      f"[stale {stale}, extra {extra}]")
stroked = [n for n, text in want.items() if "stroke" in text or "<path" not in text]
check(not stroked, f"the window symbols are filled outlines, no stroke {stroked}")
index = (ROOT / "branding" / "icons" / "theme" / "index.theme").read_text()
composer = (ROOT / "packaging" / "arch" / "icons-compose.py").read_text()
check("Directories=scalable/apps,scalable/actions," in index and "[scalable/actions]" in index
      and 'if s in ("apps", "actions"):' in composer,
      "the window symbols are in the icon theme's first layer (index.theme and the composer)")

# The editors' styles (usage audit of 2026-12-24): GNOME Text Editor's page on Grassfield's grounds, in both appearances.
styles = gen.source_styles(tokens)
check(sorted(styles) == ["grassfield-dark.xml", "grassfield.xml"], f"two GtkSourceView styles {sorted(styles)}")
bad_style = []
for dark in (False, True):
    p = gen.palette(tokens, "multicolor", dark)
    name, other = ("grassfield-dark", "grassfield") if dark else ("grassfield", "grassfield-dark")
    root = ET.fromstring(styles[f"{name}.xml"].encode())
    named = {s.get("name"): s.attrib for s in root.findall("style")}
    meta = {m.get("name"): m.text for m in root.find("metadata")}
    if (root.get("id"), root.get("parent-scheme")) != (name, "Adwaita-dark" if dark else "Adwaita"):
        bad_style.append(f"{name}: id or parent")
    if meta != {"variant": "dark" if dark else "light", ("light" if dark else "dark") + "-variant": other}:
        bad_style.append(f"{name}: {meta}")
    if (named["text"]["background"], named["text"]["foreground"]) != (p["groundView"], p["ink"]):
        bad_style.append(f"{name}: the page is not the windows' ground")
    for style in named.values():
        if style.get("background") and gen.contrast(style["foreground"] if style.get("foreground") else p["ink"], style["background"]) < 4.5:
            bad_style.append(f"{name}: {style['name']} under 4.5:1")
check(not bad_style, f"their page, text and numbers come from the tokens, hold 4.5:1 and name each other {bad_style}")
pkgbuild = (ROOT / "packaging" / "arch" / "PKGBUILD").read_text()
chosen = (ROOT / "packaging" / "dconf" / "grassfield.d" / "50-text-editor.conf").read_text()
check("--source-styles" in pkgbuild and "/usr/share/gtksourceview-5/styles/" in pkgbuild and "[org/gnome/TextEditor]\nstyle-scheme='grassfield'\n" in chosen,
      "the package installs them and the session's dconf defaults choose them")

sys.exit(1 if failures else 0)
