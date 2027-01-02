#!/usr/bin/env python3
"""The generated KDE colour schemes (ui/tools/gen-kde-colors.py; ADR-0054 amendment of 2026-12-10, UI audit 2026-12-09 section 9,
lot G): one per accent of Accent.js, appearance and Increase Contrast (36), named as the GTK themes; each a complete KDE colour
scheme (every colour set KColorScheme reads, the inactive selection, the effects) that KConfig reads; the colours are the
tokens' (re-derived here from tokens.json, not from the generator: the grounds, the selection pair, the link blue, danger, the
title bar, the inactive selection), and the plugin's palette agrees with the scheme on the roles both carry; every text role holds
4.5:1 on its set's normal and alternate grounds (A2), the selection's text on the selection; Increase Contrast puts secondary
text in the text colour and doubles the frame contrast; no colour of KDE's Breeze defaults is left; no generated file names
macOS. The plugin looks the files up under the name and directory the generator and the PKGBUILD use.
What a KDE app draws with them is tests/integration/qt_platform_theme.sh section K.
"""
import configparser
import importlib.util
import pathlib
import re
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("gen_kde_colors", ROOT / "ui" / "tools" / "gen-kde-colors.py")
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)
gtk = gen.gtk

failures = 0


def check(ok, desc):
    global failures
    print(("PASS: " if ok else "FAIL: ") + desc)
    if not ok:
        failures += 1


def hexof(kde):
    return "#%02X%02X%02X" % tuple(int(x) for x in kde.split(","))


tokens = gtk.load()
color = tokens["color"]
v = gtk.value
SETS = ("Colors:Window", "Colors:View", "Colors:Button", "Colors:Selection", "Colors:Tooltip", "Colors:Header",
        "Colors:Complementary", "Colors:Selection][Inactive", "Colors:Header][Inactive")
KEYS = {"BackgroundNormal", "BackgroundAlternate", "DecorationFocus", "DecorationHover", *gen.FOREGROUNDS}
# KDE's Breeze defaults that showed under the Grassfield title bar (KColorScheme's built-in colours and BreezeLight/BreezeDark):
# the blue selection and decorations, Breeze's greys.
BREEZE = {"#3DAEE9", "#2980B9", "#EFF0F1", "#202326", "#232629", "#FCFCFC", "#DEE0E2", "#292C30", "#1D99F3", "#DA4453", "#F67400",
          "#27AE60"}

with tempfile.TemporaryDirectory() as tmp:
    out = pathlib.Path(tmp)
    rc = gen.main(["gen-kde-colors.py", str(out)])
    files = sorted(out.glob("*.colors"))
    names = sorted(f.stem for f in files)
    gtk_names = sorted(n for n, _ in gtk.themes(tokens))
    check(rc == 0 and len(files) == 36, f"36 schemes written [{len(files)}]")
    check(names == gtk_names, "the schemes carry the GTK themes' names (Grassfield-<accent>[-hc][-dark])")
    texts = {f.stem: f.read_text() for f in files}

for title, name, dark, hc, groups in gen.schemes(tokens):
    text = texts.get(title, "")
    ini = configparser.ConfigParser(interpolation=None, strict=True)
    ini.optionxform = str
    try:
        ini.read_string(text)
        parsed = True
    except configparser.Error as e:
        parsed = False
        print(f"  {title}: {e}")
    check(parsed and all(ini.has_section(s) and KEYS <= set(ini[s]) for s in SETS),
          f"{title}: every colour set with its ten colours, the inactive selection and header")
    if not parsed:
        continue
    col = {s: {k: hexof(ini[s][k]) for k in KEYS} for s in SETS}
    a = color["dark" if dark else "light"]
    text_c = v(a["text"]).upper()
    # Owner decision Q-48 (UI audit of 2026-12-12, C4): the window ground is the Grassfield apps' windowBackground, as the views.
    view, window = v(a["windowBackground"]).upper(), v(a["windowBackground"]).upper()
    if dark:
        sel, sel_text = v(color["selectionDark"][name]), v(color["selectionDark"][name + "Text"])
    elif name == "multicolor":
        sel, sel_text = v(color["light"]["accent"]), v(color["light"]["accentText"])
    else:
        sel, sel_text = v(color["accentLight"][name]), v(color["accentLight"][name + "Text"])
    title_bar = v(tokens["titlebar"]["backgroundDark" if dark else "backgroundLight"]).upper()
    link = v(color["accentDark" if dark else "accentLight"]["blue"]).upper()
    check(col["Colors:View"]["BackgroundNormal"] == view and col["Colors:Window"]["BackgroundNormal"] == window
          and col["Colors:Tooltip"]["BackgroundNormal"] == v(a["groupFill"]).upper() and col["Colors:Header"]["BackgroundNormal"] == title_bar
          and col["Colors:Header][Inactive"]["BackgroundNormal"] == title_bar,
          f"{title}: grounds from the tokens (view and window windowBackground, tool tips groupFill, header titlebar.background)")
    check(col["Colors:Selection"]["BackgroundNormal"] == sel.upper()
          and all(col["Colors:Selection"][k] == sel_text.upper() for k in gen.FOREGROUNDS),
          f"{title}: the selection pair of Accent.js, every text role on it in the selection's text colour")
    check(col["Colors:Selection][Inactive"]["BackgroundNormal"] == v(a["inactiveSelection"]).upper()
          and col["Colors:Selection][Inactive"]["ForegroundNormal"] == text_c
          and ini["ColorEffects:Inactive"].get("ChangeSelectionColor") == "false" and ini["ColorEffects:Inactive"].get("Enable") == "false",
          f"{title}: a window that is not active selects in inactiveSelection with the text colour (R-4.1.8)")
    view_fg = col["Colors:View"]
    check(view_fg["ForegroundNormal"] == text_c and view_fg["ForegroundLink"] in (link, text_c)
          and view_fg["ForegroundNegative"] in (v(a["danger"]).upper(), text_c),
          f"{title}: text, link (one blue) and negative (danger) from the tokens")
    expected_inactive = text_c if hc else v(a["windowTextSecondary"]).upper()
    check(view_fg["ForegroundInactive"] in (expected_inactive, text_c) and (not hc or view_fg["ForegroundInactive"] == text_c),
          f"{title}: secondary text windowTextSecondary" + (", the text colour with Increase Contrast" if hc else ""))
    frame = v(tokens["material"]["borderOpacity"]) * (2 if hc else 1)
    check(abs(float(ini["KDE"]["frameContrast"]) - frame) < 1e-6
          and abs(float(ini["ColorEffects:Disabled"]["ContrastAmount"]) - (1 - v(tokens["material"]["disabledOpacity"]))) < 1e-6,
          f"{title}: frame contrast material.borderOpacity{' doubled' if hc else ''}, disabled content at control.disabledOpacity")
    low = []
    for s in SETS:
        grounds = (col[s]["BackgroundNormal"], col[s]["BackgroundAlternate"])
        for k in gen.FOREGROUNDS:
            r = min(gtk.contrast(col[s][k], g) for g in grounds)
            if r < gen.TEXT_CONTRAST:
                low.append(f"{s}/{k} {r:.2f}")
    check(not low, f"{title}: every text role 4.5:1 on its set's grounds (A2)" + (f" [{', '.join(low)}]" if low else ""))
    used = {hexof(m) for m in re.findall(r"=(\d+,\d+,\d+)$", text, re.M)}
    check(not used & BREEZE, f"{title}: no colour of KDE's Breeze defaults" + (f" [{sorted(used & BREEZE)}]" if used & BREEZE else ""))
    check(ini["General"]["ColorScheme"] == title and not re.search(r"mac\s*os|apple", text, re.I),
          f"{title}: [General] names the scheme; no macOS or Apple wording")

# The plugin's palette agrees with the scheme (the roles both carry), through the generated header.
header = (ROOT / "packaging" / "qt-platform-theme" / "src" / "QtPaletteTokens.hpp").read_text()
fields = re.findall(r"^    (?:uint32_t|double) (\w+);", re.search(r"struct Neutrals \{(.*?)\n\};", header, re.S).group(1), re.M)
for appearance in ("light", "dark"):
    row = re.search(rf"k{appearance.capitalize()}\{{([^}}]*)\}}", header).group(1).split(", ")
    plugin = dict(zip(fields, row))
    g = gen.scheme(tokens, "multicolor", appearance == "dark", False)
    check(len(row) == len(fields) and f"#{plugin['window'][2:]}" == g["Colors:Window"]["BackgroundNormal"]
          and f"#{plugin['base'][2:]}" == g["Colors:View"]["BackgroundNormal"]
          and float(plugin["stripeOpacity"]) == v(tokens["files"]["stripeOpacity"]),
          f"the plugin's {appearance} palette: window and view grounds as the scheme's, alternate rows at files.stripeOpacity")
    check(f"#{plugin['card'][2:]}" == v(color[appearance]["groupFill"]).upper(), f"the plugin's {appearance} menus and tool tips are on groupFill, as the GTK themes' popovers")

# The plugin looks the schemes up where the PKGBUILD installs them, under the generator's names.
plugin = (ROOT / "packaging" / "qt-platform-theme" / "src" / "GrassfieldThemePlugin.cpp").read_text()
pkgbuild = (ROOT / "packaging" / "arch" / "PKGBUILD").read_text()
check('kSchemeDir = QStringLiteral("grassfield/color-schemes/")' in plugin and 'QStringLiteral("Grassfield-")' in plugin
      and 'QStringLiteral("-hc")' in plugin and 'QStringLiteral("-dark")' in plugin and 'QStringLiteral(".colors")' in plugin
      and '"KDE_COLOR_SCHEME_PATH"' in plugin and "QStandardPaths::GenericDataLocation" in plugin,
      "the plugin names grassfield/color-schemes/Grassfield-<accent>[-hc][-dark].colors in KDE_COLOR_SCHEME_PATH")
check(gen.INSTALL_DIR == "/usr/share/grassfield/color-schemes" and "gen-kde-colors.py\" \"$srcdir/kde-colors\"" in pkgbuild
      and '"$srcdir"/kde-colors/*.colors "$pkgdir/usr/share/grassfield/color-schemes/"' in pkgbuild,
      "the PKGBUILD generates the schemes and installs them in /usr/share/grassfield/color-schemes")
check("kdeglobals" not in re.sub(r"//.*", "", plugin), "the plugin's code never names kdeglobals (no file of the user's)")

print(f"kde_colors: {failures} failure(s)")
sys.exit(1 if failures else 0)
