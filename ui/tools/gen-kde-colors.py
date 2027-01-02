#!/usr/bin/env python3
"""Generate the Grassfield KDE colour schemes from ui/tokens/tokens.json (stdlib only; ADR-0054 amendment of 2026-12-10, the UI
audit of 2026-12-09, section 9 and lot G).

KDE apps take most colours from the Qt palette, which the Qt platform-theme plugin already serves from the tokens
(packaging/qt-platform-theme); what they draw with KColorScheme (view and header grounds, link, negative, neutral and positive
text, focus and hover decorations, the selection of an inactive window) comes from a KDE colour scheme file, and KDE's own
colour scheme manager applies Breeze's when none is named. The plugin names one of these files in the application property
KDE_COLOR_SCHEME_PATH (what KColorScheme reads first, KF6 kcolorscheme), for the appearance, accent and contrast the Settings
portal publishes, and changes it live. No file of the user's (kdeglobals) is read or written.

36 schemes: Grassfield-<accent>[-hc][-dark].colors, one per accent of ui/Grassfield/Ui/Accent.js, appearance (-dark) and
Increase Contrast (-hc), the names of the GTK themes (ui/tools/gen-gtk-themes.py). Installed in
/usr/share/grassfield/color-schemes, outside KDE's own color-schemes directory, so no colour scheme list of another session
offers them.

Colours (the roles of the generated GTK themes and of the plugin's palette, gen-gtk-themes.py palette(), so that a KDE app shows
one palette under the Grassfield title bar):
  Window        windowBackground, the Grassfield apps' window ground (owner decision Q-48; UI audit of 2026-12-12, C4); alternate
                rows the fill colour laid on it at files.stripeOpacity (Files' stripes)
  View          windowBackground; alternate rows the same stripe (the plugin's AlternateBase)
  Button        the control fill over the window (Button.qml), alternate alike
  Selection     the selection pair (the light accent and its text colour; color.selectionDark in the dark appearance), every
                text role in the selection's text colour; a window that is not active selects in inactiveSelection with the
                text colour ([Colors:Selection][Inactive], R-4.1.8; the inactive effects are off)
  Tooltip       groupFill, a surface above the window, as the plugin's ToolTipBase and the GTK themes' popovers (ADR-0129)
  Header        the title bar of the compositor plugin (titlebar.background*), active and inactive alike
  Complementary the dark appearance's window and text in both appearances (Plasma's dark surfaces)
Text roles on each ground: normal the text colour; inactive windowTextSecondary (the text colour with Increase Contrast, as the
shell's contrastBoost); active the accent's ink (Accent.js accentInk); link and visited one blue (accentLight.blue /
accentDark.blue); negative color.*.danger; neutral and positive the yellow and green accents' ink. A role that does not hold
4.5:1 (gate A2) on its set's grounds takes the text colour. Decorations: focus the focus colour of the GTK themes (the accent
where it holds control.focusRingMinContrast, else the text colour), hover the accent.
A disabled control's content fades toward its ground to control.disabledOpacity (KDE's contrast fade at 1 - disabledOpacity).
Frames: frameContrast material.borderOpacity, doubled with Increase Contrast (the shell's doubled edge), and KDE's 0 to 10
`contrast` the same strength on its scale.

Usage: gen-kde-colors.py OUTDIR     write OUTDIR/Grassfield-*.colors
       gen-kde-colors.py --list     print the scheme names
"""
import importlib.util
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
_spec = importlib.util.spec_from_file_location("gen_gtk_themes", ROOT / "ui" / "tools" / "gen-gtk-themes.py")
gtk = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(gtk)

value = gtk.value
TEXT_CONTRAST = gtk.TEXT_CONTRAST  # gate A2: text 4.5:1
INSTALL_DIR = "/usr/share/grassfield/color-schemes"  # the plugin looks up grassfield/color-schemes in the data directories
FOREGROUNDS = ("ForegroundNormal", "ForegroundInactive", "ForegroundActive", "ForegroundLink", "ForegroundVisited",
               "ForegroundNegative", "ForegroundNeutral", "ForegroundPositive")
SETS = ("Window", "View", "Button", "Selection", "Tooltip", "Header", "Complementary")
KDE_CONTRAST_SCALE = 10  # KColorScheme's `contrast` key runs from 0 to 10 (KColorScheme::contrastF reads a tenth of it)


def scheme_name(name, dark, hc=False):
    return gtk.theme_name(name, dark, hc)


def accent_ink(tokens, name, dark):
    """Accent.js accentInk: the dark accent in the dark appearance; in the light one the darker shade of color.accentInkLight
    where the accent has one (yellow, green), else the light accent; multicolor the palette's own accent."""
    color = tokens["color"]
    if name == "multicolor":
        return value(color["dark" if dark else "light"]["accent"])
    if dark:
        return value(color["accentDark"][name])
    ink = color.get("accentInkLight", {}).get(name)
    return value(ink) if ink is not None else value(color["accentLight"][name])


def readable(colour, grounds, fallback):
    """`colour` where it holds A2's 4.5:1 on every ground, else `fallback` (the text colour)."""
    return colour if min(gtk.contrast(colour, g) for g in grounds) >= TEXT_CONTRAST else fallback


def foregrounds(tokens, name, dark, hc, grounds):
    """The eight text roles of a colour set on `grounds` (its normal and alternate backgrounds)."""
    color = tokens["color"]
    appearance = color["dark" if dark else "light"]
    text = value(appearance["text"])
    secondary = text if hc else value(appearance["windowTextSecondary"])
    link = value(color["accentDark" if dark else "accentLight"]["blue"])
    roles = {"ForegroundNormal": text, "ForegroundInactive": secondary, "ForegroundActive": accent_ink(tokens, name, dark),
             "ForegroundLink": link, "ForegroundVisited": link, "ForegroundNegative": value(appearance["danger"]),
             "ForegroundNeutral": accent_ink(tokens, "yellow", dark), "ForegroundPositive": accent_ink(tokens, "green", dark)}
    return {role: readable(c, grounds, text) for role, c in roles.items()}


def colour_set(tokens, name, dark, hc, normal, alternate, focus, hover):
    out = {"BackgroundNormal": normal, "BackgroundAlternate": alternate}
    out.update(foregrounds(tokens, name, dark, hc, (normal, alternate)))
    out.update({"DecorationFocus": focus, "DecorationHover": hover})
    return out


def scheme(tokens, name, dark, hc):
    """{group: {key: value}} of one scheme, every colour as #RRGGBB."""
    p = gtk.palette(tokens, name, dark)
    material = tokens["material"]
    appearance = tokens["color"]["dark" if dark else "light"]
    fill = value(appearance["fill"])
    stripe = value(tokens["files"]["stripeOpacity"])
    window, view, ink = p["groundWindow"], p["groundView"], p["ink"]
    focus, accent = p["focus"], p["accent"]
    sets = {
        "Window": colour_set(tokens, name, dark, hc, window, gtk.mix(window, fill, stripe), focus, accent),
        "View": colour_set(tokens, name, dark, hc, view, gtk.mix(view, fill, stripe), focus, accent),
        "Button": colour_set(tokens, name, dark, hc, p["buttonBg"], p["buttonBg"], focus, accent),
        "Tooltip": colour_set(tokens, name, dark, hc, p["groundCard"], p["groundCard"], focus, accent),
        "Header": colour_set(tokens, name, dark, hc, p["groundTitlebar"], window, focus, accent),
    }
    selection = {"BackgroundNormal": p["selection"], "BackgroundAlternate": p["selection"]}
    selection.update({role: p["selectionText"] for role in FOREGROUNDS})
    selection.update({"DecorationFocus": p["selectionText"], "DecorationHover": p["selectionText"]})
    sets["Selection"] = selection
    inactive = {"BackgroundNormal": p["inactiveSelection"], "BackgroundAlternate": p["inactiveSelection"]}
    inactive.update({role: ink for role in FOREGROUNDS})
    inactive.update({"DecorationFocus": ink, "DecorationHover": ink})
    dp = gtk.palette(tokens, name, True)
    sets["Complementary"] = colour_set(tokens, name, True, hc, dp["groundWindow"], dp["buttonBg"], dp["focus"], dp["accent"])

    groups = {f"Colors:{s}": sets[s] for s in SETS}
    groups["Colors:Selection][Inactive"] = inactive
    groups["Colors:Header][Inactive"] = dict(sets["Header"])
    frame = value(material["borderOpacity"]) * (2 if hc else 1)
    disabled_fade = 1 - value(material["disabledOpacity"])
    groups["ColorEffects:Disabled"] = {"Enable": "true", "IntensityEffect": "0", "ColorEffect": "0", "ContrastEffect": "1",
                                       "ContrastAmount": gtk.num(disabled_fade)}
    groups["ColorEffects:Inactive"] = {"Enable": "false", "ChangeSelectionColor": "false"}
    title = scheme_name(name, dark, hc)
    groups["General"] = {"ColorScheme": title, "Name": title}
    groups["KDE"] = {"contrast": str(round(frame * KDE_CONTRAST_SCALE)), "frameContrast": gtk.num(frame)}
    groups["WM"] = {"activeBackground": p["groundTitlebar"], "activeBlend": p["groundTitlebar"], "activeForeground": ink,
                    "inactiveBackground": p["groundTitlebar"], "inactiveBlend": p["groundTitlebar"],
                    "inactiveForeground": p["textSecondary"] if not hc else ink}
    return groups


def kde_colour(hex_colour):
    h = hex_colour.lstrip("#")
    return ",".join(str(int(h[i:i + 2], 16)) for i in (0, 2, 4))


def render(name, dark, hc, groups):
    out = [f"# GENERATED by ui/tools/gen-kde-colors.py from ui/tokens/tokens.json. Do not edit.",
           f"# {scheme_name(name, dark, hc)}: the Grassfield KDE colour scheme of the {name} accent"
           f"{', dark appearance' if dark else ', light appearance'}{', Increase Contrast' if hc else ''}."]
    for group in sorted(groups):
        out.append("")
        out.append(f"[{group}]")
        for key in sorted(groups[group]):
            v = groups[group][key]
            out.append(f"{key}={kde_colour(v) if isinstance(v, str) and v.startswith('#') else v}")
    return "\n".join(out) + "\n"


def schemes(tokens):
    """(scheme name, accent, dark, hc, groups) for every scheme."""
    out = []
    for name in gtk.accent_names(tokens):
        for hc in (False, True):
            for dark in (False, True):
                out.append((scheme_name(name, dark, hc), name, dark, hc, scheme(tokens, name, dark, hc)))
    return out


def main(argv):
    tokens = gtk.load()
    if argv[1:] == ["--list"]:
        print("\n".join(s[0] for s in schemes(tokens)))
        return 0
    if len(argv) != 2 or argv[1].startswith("-"):
        print(__doc__, file=sys.stderr)
        return 2
    out = pathlib.Path(argv[1])
    out.mkdir(parents=True, exist_ok=True)
    all_schemes = schemes(tokens)
    for title, name, dark, hc, groups in all_schemes:
        (out / f"{title}.colors").write_text(render(name, dark, hc, groups))
    print(f"gen-kde-colors: {len(all_schemes)} schemes in {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
