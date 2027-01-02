#!/usr/bin/env python3
"""The Qt widget style without a display (ADR-0129, packaging/qt-platform-theme/style); tests/integration/qt_controls.sh measures what it draws.

  python3 -I tests/ci/qt_style_tokens.py             the checks, exit 1 on a failure
  python3 -I tests/ci/qt_style_tokens.py --selftest  the reader of the sources on fixed samples

  * no literal: in the sources, outside comments and strings, a number is 0, 1 or 2 (a state, a side, a half or both sides), one of ALLOWED below with its
    reason, or a token; a colour is never written (hex, a QColor or QRgb of numbers, a name of Qt's other than the transparent one);
  * every size, radius and opacity the generator hands the style is used by it;
  * A2: on the window's, a group's and a sidebar's ground, in both appearances, with every accent, the texts hold 4.5:1 on the fills they are written on
    and the glyphs 3:1;
  * a KDE application has the colour of the selection for an accent: by it, as by the accent's own, each accent is found again in its appearance, with its
    line at 3:1 on the three grounds;
  * the style's key, the platform theme that asks for it, the kdeglobals of the session and the package agree."""
import importlib.util
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STYLE = ROOT / "packaging" / "qt-platform-theme" / "style"
GENERATED = "QtStyleTokens.hpp"
# A file, the numbers it may hold and how many times, and why none of them is a design value.
ALLOWED = {
    "Inks.cpp": ({"0.04045": 1, "12.92": 1, "0.055": 1, "1.055": 1, "2.4": 1, "0.2126": 1, "0.7152": 1, "0.0722": 1, "0.05": 2, "8": 1},
                 "WCAG's relative luminance and contrast; how many palettes are kept"),
    "GrassfieldStyle.hpp": ({"5": 1}, "what KDE's QML spin box keeps round its text whatever the style"),
    "GrassfieldStyle.cpp": ({"255": 1}, "a tool tip's window is opaque: QStyle counts to 255"),
    "Buttons.cpp": ({"3.0": 1}, "the dot of a radio button is a third of it, as RadioButton.qml"),
    "Paint.cpp": ({"0.5": 1, "180": 1}, "the nearest whole number; a symbol turned over"),
    "Paint.hpp": ({"3": 1}, "a flag: both ends"),
    "Ranges.cpp": ({"16": 3, "60": 1, "270": 1, "240": 1, "360": 1, "300": 1, "3": 1},
                   "a frame in ms and how many a wait may miss; QPainter's sixteenths of a degree; where QDial's ends are; an index of the curve"),
}
NUMBER = re.compile(r"(?<![\w.])(\d+(?:\.\d+)?)(?![\w.])")
COLOUR = re.compile(r"\b0x[0-9A-Fa-f]{6,8}\b|#[0-9A-Fa-f]{6}|\bq?[rR]gba?\(\s*\d|\bfromRgb\(\s*\d|\bQColor\(\s*[\"\d]|\bQt::(?!transparent\b)"
                    r"(?:white|black|red|green|blue|cyan|magenta|yellow|gr[ae]y|dark[A-Z]\w*|light[A-Z]\w*)\b")
failures = 0


def check(ok, text):
    global failures
    failures += not ok
    print(f"{'PASS' if ok else 'FAIL'}: {text}")


def code(text):
    """The C++ outside comments, strings and preprocessor lines, the lines kept."""
    text = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group().count("\n"), text, flags=re.S)
    lines = []
    for line in text.split("\n"):
        line = re.sub(r'"(?:\\.|[^"\\])*"', '""', line)
        line = re.sub(r"//.*", "", line)
        lines.append("" if line.lstrip().startswith("#") else line)
    return lines


def literals(name, text, allowed):
    """What a source writes itself: (line, value)."""
    found, left = [], dict(allowed)
    strings = text.split("\n")
    for n, line in enumerate(code(text), 1):
        for hit in COLOUR.finditer(re.sub(r"//.*", "", strings[n - 1]) if not strings[n - 1].lstrip().startswith("#") else ""):
            found.append((n, hit.group()))
        for hit in NUMBER.finditer(line):
            value = hit.group(1)
            if float(value) in (0, 1, 2):
                continue
            left[value] = left.get(value, 0) - 1
            if left[value] < 0:
                found.append((n, value))
    return found


def selftest():
    samples = (("return 24;", 1), ("return tokens::buttonHeight / 2.0;", 0), ("p->setPen(Qt::red); // 12", 1), ("c = QColor(1, 2, 3);", 2),
               ("x = QColor::fromRgb(0xFF0000FF);", 1), ('call("24 #112233x");', 1), ("// 24 px\n#define N 24\nint a = 0;", 0), ("return Qt::transparent;", 0),
               ("QRgb(0xFF000000u | rgb)", 0), ("r.adjusted(1, 1, -1, -1)", 0), ("width + 3.5", 1))
    for text, want in samples:
        got = literals("sample", text, {})
        check(len(got) == want, f"{text!r}: {want} literal(s) {got}")


if sys.argv[1:] == ["--selftest"]:
    selftest()
    sys.exit(failures > 0)

sources = {p.name: p.read_text() for p in sorted(STYLE.glob("*.[ch]pp")) if p.name != GENERATED}
written = [f"{name}:{n}: {value}" for name, text in sources.items() for n, value in literals(name, text, ALLOWED.get(name, ({}, ""))[0])]
check(not written, f"no literal size, opacity or colour in the style's {len(sources)} sources [{'; '.join(written[:5])}]")
header, everything = (STYLE / GENERATED).read_text(), "\n".join(sources.values())
names = re.findall(r"^inline constexpr \w+ (\w+?)(?:\[\])?(?:\{| =)", header, flags=re.M)
unused = [n for n in names if not re.search(rf"\btokens::{n}\b", everything)]
missing = sorted(set(re.findall(r"\btokens::(\w+)", everything)) - set(re.findall(r"\w+", header)))
check(len(names) > 50 and not unused and not missing, f"each of the {len(names)} generated values is used, and every one the style names is generated [{' '.join(unused + missing)}]")

# --- A2 --------------------------------------------------------------------------------------------------------------------------
spec = importlib.util.spec_from_file_location("gen", ROOT / "ui" / "tools" / "gen-gtk-themes.py")
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)
tokens = gen.load()
value, over, contrast = gen.value, gen.mix, gen.contrast
material, control, files = tokens["material"], tokens["control"], tokens["files"]
for dark in (False, True):
    color = {k: v if isinstance(v, str) else value(v) for k, v in tokens["color"]["dark" if dark else "light"].items() if isinstance(v, (str, dict)) and "value" in v}
    ink, quiet, on_track, ground_fill = color["text"], color["windowTextSecondary"], color["textSecondary"], color["fill"]
    amount = value(material["fillOpacity" if dark else "fillOpacityLight"])
    texts, glyphs = [], []
    for place in ("windowBackground", "groupFill", "sidebarFill"):
        ground = color[place]
        fill = over(ground, ground_fill, amount)
        hover, pressed = (over(fill, color["hover"], value(t)) for t in (material["hoverOpacity"], control["pressedOpacity"]))
        # Tabs.cpp: the plate of the current tab of a page, the track of documents and its plate.
        plate = over(fill, ground_fill, amount) if dark else color["windowBackground"]
        track = fill if dark else over(ground, ground_fill, value(files["tabTrackOpacityLight"]))
        pill = over(track, color["chipFill"], amount if dark else value(files["tabPillOpacityLight"]))
        on = over(ground, ground_fill, amount * value(material["hoverActiveFactor"]))
        field = fill if dark else ground
        texts += [(f"{what} on {place}", a, b) for what, a, b in (
            ("the name of a button", ink, fill), ("one under the pointer", ink, hover), ("one that is pressed", ink, pressed), ("a tool button that is on", ink, on),
            ("the tab of a page", ink, fill), ("the current one", ink, plate), ("the tab of a document", on_track, track), ("the current one of them", ink, pill),
            ("the text of a field", ink, field), ("what an empty field asks for", color["fieldPlaceholder"], field),
            ("a shortcut, a column's title", quiet, ground), ("what is on in a window at rest", ink, over(ground, ground_fill, value(control["inactiveFillOpacityDark" if dark else "inactiveFillOpacity"]))))]
        glyphs += [(f"{what} on {place}", a, b) for what, a, b in (
            ("the cross of a tab", on_track, track), ("that of the current one", on_track, pill), ("the chevron of a button", ink, fill),
            ("the edge of a check box that is off", over(fill, color["materialBorder"], value(control["offEdgeOpacity"])), ground))]
    for name in gen.accent_names(tokens):
        p = gen.palette(tokens, name, dark)
        texts += [(f"a selection in {name}", p["selectionText"], p["selection"]), (f"the row of a menu in {name}", p["accentText"], p["accent"])]
        glyphs += [(f"the keyboard's ring in {name}", p["focus"], p["groundWindow"]), (f"the horizon line in {name}", p["accentLine"], p["groundWindow"])]
    for what, pairs, least in (("text", texts, 4.5), ("glyphs, lines and rings", glyphs, 3)):
        worst = min(pairs, key=lambda pair: contrast(pair[1], pair[2]))
        low = [f"{name} {contrast(a, b):.2f}" for name, a, b in pairs if contrast(a, b) < least]
        check(not low, f"A2, {'dark' if dark else 'light'}: {what}, {len(pairs)} pairs at {least}:1 [{'; '.join(low[:4]) or f'the least: {worst[0]}, {contrast(worst[1], worst[2]):.2f}'}]")

# Inks.cpp known(): the first row of the table whose accent or selection is the palette's, of the rows it looks at.
rows = [(dark == "dark", *(int(n, 16) for n in numbers.split(", "))) for numbers, dark in
        re.findall(r"^    \{(?:(?:true|false), )?(0x\w{6}(?:, 0x\w{6}){3})\}, // \w+, (light|dark)$", header, flags=re.M)]
own = re.search(r"\bif \(a\.dark != dark\)\s*continue;", sources["Inks.cpp"]) is not None
for dark in (False, True):
    low = []
    for name in gen.accent_names(tokens):
        p = gen.palette(tokens, name, dark)
        for what, asked in (("selection", p["selection"]), ("accent", p["accent"])):
            found = next((f"#{row[3]:06X}" for row in rows if (not own or row[0] == dark) and int(asked[1:], 16) in (row[1], row[4])), None)
            grounds = [value(tokens["color"]["dark" if dark else "light"][g]) for g in ("windowBackground", "groupFill", "sidebarFill")]
            if found is None or found.lower() != p["accentLine"].lower() or min(contrast(found, g) for g in grounds) < 3:
                low.append(f"{name} by its {what}: {found}, not {p['accentLine']}")
    check(len(rows) == 2 * len(gen.accent_names(tokens)) and not low, f"{'dark' if dark else 'light'}: each accent is found by its colour and by its selection's [{'; '.join(low)}]")

# --- the names --------------------------------------------------------------------------------------------------------------------
keys = json.loads((STYLE / "grassfield-style.json").read_text())["Keys"]
theme = (STYLE.parent / "src" / "GrassfieldThemePlugin.cpp").read_text()
asked = re.search(r"kStyleNames\{([^}]*)\}", theme)
asked = re.findall(r'"(\w+)"', asked.group(1)) if asked else []
check(keys == ["grassfield"] and asked == ["grassfield", "Fusion"], f"the plugin's key is the first style the platform theme asks for, and Fusion is behind it [{keys}, {asked}]")
globals_ = [line for line in (ROOT / "packaging" / "xdg-config" / "kdeglobals").read_text().split("\n") if line.strip() and not line.startswith("#")]
check(globals_ == ["[KDE]", "widgetStyle=grassfield"], f"the session's kdeglobals names the style and nothing else [{globals_}]")
pkgbuild = (ROOT / "packaging" / "arch" / "PKGBUILD").read_text()
check('install -Dm644 "$root/packaging/xdg-config/kdeglobals" "$pkgdir/usr/share/grassfield/xdg-config/kdeglobals"' in pkgbuild
      and 'XDG_CONFIG_DIRS="/usr/share/grassfield/xdg-config:' in (ROOT / "packaging" / "uwsm" / "env-grassfield").read_text(),
      "the package installs it where the session, and no other, looks")
cmake = (STYLE / "CMakeLists.txt").read_text()
check("add_subdirectory(style)" in (STYLE.parent / "CMakeLists.txt").read_text() and "DESTINATION lib/qt6/plugins/styles" in cmake
      and all(name in cmake for name in sources if name.endswith(".cpp")), "the project builds every source of the style and installs it with Qt's styles")
sys.exit(failures > 0)
