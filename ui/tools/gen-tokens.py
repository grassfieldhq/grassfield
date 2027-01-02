#!/usr/bin/env python3
"""Generate ui/Grassfield/Ui/Tokens.qml, the compositor plugin's token header and the Settings portal backend's accent
palette, from ui/tokens/tokens.json (stdlib only).

Usage: gen-tokens.py [--check]
  --check  do not write; exit 1 if a generated file is stale.

The compositor plugin draws with its own renderer: the groups in PLUGIN_GROUPS are also written as C++ constants to
compositor/src/core/ThemeTokens.hpp (numbers, and colours as 0xRRGGBB), read by compositor/src/core/Theme.hpp (ADR-0003:
one source of values for both renderers; ADR-0015).
The Settings portal backend (ADR-0035 D-8) publishes the accent colour to other toolkits: the accents of
ui/Grassfield/Ui/Accent.js (multicolor = the palettes' own `accent`, then `color.accentLight` / `color.accentDark`) are
written to apps/portal-settings/src/PaletteTokens.hpp.
The Qt platform-theme plugin (ADR-0054) serves a palette made from the tokens: its neutrals, opacities and accents are written
to packaging/qt-platform-theme/src/QtPaletteTokens.hpp. Its widget style (ADR-0129) draws the controls of Qt apps: their sizes,
radii, opacities and inks, and the outlines of the symbols in them, are written to packaging/qt-platform-theme/style/QtStyleTokens.hpp.
The cursor theme is built by a shell script, also at runtime for the pointer colours (ADR-0014): the `cursor` group is written
as shell assignments to branding/cursors/tokens.sh, which branding/cursors/build.sh sources (colours, the rim, the arrow, the
busy arc, the XCursor sizes: no design value written in the script).
"""
import json
import pathlib
import re
import sys

UI = pathlib.Path(__file__).resolve().parent.parent
SRC = UI / "tokens" / "tokens.json"
DST = UI / "Grassfield" / "Ui" / "Tokens.qml"
PLUGIN_DST = UI.parent / "compositor" / "src" / "core" / "ThemeTokens.hpp"
PLUGIN_GROUPS = ("titlebar", "window", "tiling")  # window: the capsule the apps draw (ADR-0015 P7, R-4.1.6); tiling: ADR-0036
# Single tokens of other groups the plugin also reads: the fold's timing (cahier des charges R-4.3.1; core/Minimize.hpp) and the
# sprout of a window opened from its Dock tile (owner decision Q-54; core/Sprout.hpp); the drop that takes its place there (Q-191,
# ADR-0126; core/Drop.hpp); the drop ring and the number of a zone shown
# during a drag (ADR-0079, tiling.md TL39).
PLUGIN_TOKENS = ("motion.foldDuration", "motion.foldTravel", "motion.restoreDuration", "motion.reducedMax", "motion.curveEnter",
                 "motion.curveExit", "motion.slow", "motion.sproutFrom", "motion.sproutDuration", "motion.curveSprout",
                 "motion.dropOut", "motion.dropIn", "motion.curveDropRise", "motion.curveDropGrow", "motion.curveDropIn",
                 "mist.tintLight", "mist.tintDark", "mist.classDockLight", "mist.classDockDark", "mist.saturation", "mist.edgeOpacityLight",
                 "mist.edgeOpacityDark", "mist.grainLight", "mist.grainDark", "mist.grainStrengthLight", "mist.grainStrengthDark", "color.brand.forest", "shadow.menuOpacity",
                 "drop.ringWidth", "drop.ringGap",
                 "typography.titleSize")
PORTAL_DST = UI.parent / "apps" / "portal-settings" / "src" / "PaletteTokens.hpp"
QT_THEME_DST = UI.parent / "packaging" / "qt-platform-theme" / "src" / "QtPaletteTokens.hpp"
QT_STYLE_DST = UI.parent / "packaging" / "qt-platform-theme" / "style" / "QtStyleTokens.hpp"
SYMBOLS = UI.parent / "branding" / "icons" / "symbolic" / "16"  # the drawings for 16 px (ADR-0122)
# What the Qt widget style (ADR-0129) reads, by the name it has in C++: numbers, and levels (a value and its Increase Contrast one).
QT_STYLE_NUMBERS = {
    "buttonHeight": "control.buttonHeight", "buttonMinWidth": "control.buttonMinWidth", "buttonPadding": "spacing.lg", "gap": "spacing.xs", "pad": "spacing.sm",
    "fieldHeight": "control.fieldHeight", "fieldPadding": "spacing.sm", "stepperWidth": "control.stepperWidth", "stepperInset": "control.stepperInset",
    "comboPadding": "spacing.md", "chevronSize": "control.chevronSize", "boxSize": "control.checkBoxSize", "boxGap": "control.checkBoxGap",
    "markInset": "control.checkMarkInset", "borderWidth": "control.borderWidth", "focusOutline": "control.focusOutline", "focusGap": "control.focusGap",
    "focusMinContrast": "control.focusRingMinContrast", "sliderHeight": "control.sliderHeight", "knobWidth": "control.sliderKnobWidth",
    "knobHeight": "control.sliderKnob", "knobShadowBlur": "control.knobShadowBlur", "knobShadowOffset": "control.knobShadowOffsetY", "stopSize": "control.sliderStopSize",
    "stopOffset": "control.sliderStopOffset", "lineThickness": "horizon.thickness", "sweepFraction": "horizon.sweepFraction", "sweepDuration": "horizon.sweepDuration",
    "thumbWidth": "control.scrollbarWidth", "thumbInset": "control.scrollbarInset", "thumbMinLength": "control.scrollbarMinLength",
    "thumbOpacity": "control.scrollbarThumbOpacity", "thumbPressedOpacity": "control.scrollbarPressedOpacity", "segmentInset": "control.segmentPillInset",
    "dividerHeight": "control.segmentDividerHeight", "segmentPadding": "spacing.md", "tabHeight": "files.tabHeight", "tabTrackOpacityLight": "files.tabTrackOpacityLight", "tabPillOpacityLight": "files.tabPillOpacityLight", "tabCloseSize": "control.chevronSize",
    "closeSpan": "control.closeSpan", "glyphStroke": "window.capsuleGlyphStroke", "zoomSpan": "window.capsuleZoomSpan", "zoomRadius": "window.capsuleZoomRadius",
    "menuPadding": "menu.padding", "menuRow": "menu.itemHeight", "menuMinWidth": "menu.minWidth", "menuItemPadding": "menu.itemPadding", "menuCheckInset": "menu.checkInset",
    "menuIcon": "menu.iconSize", "menuSeparator": "menu.separatorHeight", "menuShortcutGap": "menu.shortcutGap", "menuScroller": "menu.scrollStrip",
    "menuOverlap": "menu.submenuOverlap", "barHeight": "menubar.height", "barItemPadding": "menubar.itemPadding", "rowHeight": "files.listRowHeight",
    "headerHeight": "files.listHeaderHeight", "tipPaddingX": "control.tooltipPaddingX", "tipPaddingY": "control.tooltipPaddingY",
    "radiusControl": "radius.control", "radiusSmall": "radius.small", "radiusRow": "radius.highlight", "radiusMenu": "radius.menu", "radiusGroup": "radius.group",
    "titleWeight": "typography.titleWeight", "menuSize": "typography.menuSize", "captionSize": "typography.captionSize", "hoverOpacity": "material.hoverOpacity", "pressedOpacity": "control.pressedOpacity", "disabledOpacity": "material.disabledOpacity",
    "onFactor": "material.hoverActiveFactor", "knobShadowOpacity": "control.knobShadowOpacity", "stopOpacity": "control.sliderStopOpacity",
    "bandOpacity": "files.rubberBandOpacity"}
QT_STYLE_LEVELS = {"borderOpacity": "material.borderOpacity", "offEdgeOpacity": "control.offEdgeOpacity", "trackOpacity": "horizon.trackOpacity"}
QT_STYLE_MARKS = ("checkmark", "minus", "chevron-down", "chevron-right", "chevron-up-down")
CURSOR_DST = UI.parent / "branding" / "cursors" / "tokens.sh"
PLYMOUTH_DST = UI.parent / "packaging" / "plymouth" / "tokens.sh"


def is_leaf(node):
    return isinstance(node, dict) and "value" in node


def leaf_at(data, path):
    """The leaf a dotted token path names (radius.group), or SystemExit."""
    node = data
    for part in path.split("."):
        if not isinstance(node, dict) or part not in node:
            raise SystemExit(f"tokens.json: a reference names {path}, which is not a token")
        node = node[part]
    if not is_leaf(node):
        raise SystemExit(f"tokens.json: a reference names {path}, which is not a token")
    return node


def resolve_refs(data):
    """Component tokens that point at a primitive (cahier des charges R-5.1.3: scales defined once, component tokens refer to
    them). A leaf may say
        "ref": "radius.group"                  it is that token,
        "minus": "search.rowInset"             less another token (a shape nested at that inset: concentric),
        "plus": "spacing.md"                   and another token, or a list of them (a row with its padding: the In Progress
                                               capsule's height; a text past its icon: the icon's inset, the icon and a gap),
        "times": 0.5 or "notification.iconSize" times a number or a token (half a height: full; a ratio: an icon tile),
        "fixed": true                          the primitive's number, not its density or text size scaling,
    and keeps its "value", which must equal what the reference gives (readers of tokens.json see the number). Tokens.qml binds
    the property to the referenced ones, so changing a primitive moves every token that refers to it, and a reference follows
    its primitive's density and textScale marks (it takes none of its own). "fixed" is for a token on a step of a scaled
    primitive (spacing.*, the type scale) whose surface does not follow Density or Text Size yet: Tokens.qml writes the step's
    number, so nothing scales that did not scale before, and the reference still names the step (moving the step without the
    token fails here). An "increaseContrast" value applies on top of a reference (docs/design-system.md section 3)."""
    exprs = {}

    def walk(node, path):
        if is_leaf(node):
            if "ref" in node:
                exprs[".".join(path)] = node
            return
        if isinstance(node, dict):
            for key, child in node.items():
                if not key.startswith("_") and isinstance(child, dict):
                    walk(child, path + [key])

    walk(data, [])

    def value_of(path, seen):
        leaf = leaf_at(data, path)
        if "ref" not in leaf:
            return leaf["value"]
        if path in seen:
            raise SystemExit(f"tokens.json: {path} refers to itself through {' -> '.join(seen)}")
        return computed(path, leaf, seen + (path,))

    def operand(x, seen):
        return x if isinstance(x, (int, float)) and not isinstance(x, bool) else value_of(x, seen)

    def computed(path, leaf, seen):
        v = value_of(leaf["ref"], seen)
        if "minus" in leaf:
            v = v - operand(leaf["minus"], seen)
        if "plus" in leaf:
            v = v + sum(operand(a, seen) for a in added(leaf))
        if "times" in leaf:
            v = v * operand(leaf["times"], seen)
        return v

    def added(leaf):
        """What "plus" adds: one token or number, or a list of them."""
        return leaf["plus"] if isinstance(leaf["plus"], list) else [leaf["plus"]]

    def qml_name(path):
        return camel(*path.split("."))

    def scaled(path, seen=()):
        """The density or textScale marks a token's value follows at run time, through its references."""
        leaf = leaf_at(data, path)
        if "ref" not in leaf:
            return {m for m in ("density", "textScale") if leaf.get(m)}
        if leaf.get("fixed") or path in seen:
            return set()
        return scaled(leaf["ref"], seen + (path,))

    for path, leaf in exprs.items():
        v = computed(path, leaf, (path,))
        if abs(float(v) - float(leaf["value"])) > 1e-9:
            raise SystemExit(f"tokens.json: {path} says {leaf['value']} but {leaf['ref']} gives {v}: update its value")
        for mark in ("density", "textScale"):
            if mark in leaf:
                raise SystemExit(f"tokens.json: {path}: a reference follows its primitive; it takes no \"{mark}\" mark")
        group = path.split(".")[0]
        if "fixed" in leaf:
            if leaf["fixed"] is not True:
                raise SystemExit(f"tokens.json: {path}: \"fixed\" is true or absent")
            if not scaled(leaf["ref"]):
                raise SystemExit(f"tokens.json: {path}: {leaf['ref']} follows neither density nor text size; drop \"fixed\"")
            if "minus" in leaf or "plus" in leaf or "times" in leaf:
                raise SystemExit(f"tokens.json: {path}: a fixed reference is the step's number; it takes no minus, plus or times")
            leaf["_qml"] = qml_literal(leaf["value"])
            continue
        # The compositor plugin reads its groups as raw constants (generate_plugin): a reference there to a primitive scaled by
        # density would draw one size in the shell and another in the plugin's titlebars (as a density mark would, below).
        if (group in PLUGIN_GROUPS or path in PLUGIN_TOKENS) and "density" in scaled(leaf["ref"]):
            raise SystemExit(f"tokens.json: {path}: the compositor plugin reads it as a constant; refer to {leaf['ref']} with \"fixed\": true")
        expr = qml_name(leaf["ref"])
        if "minus" in leaf:
            m = leaf["minus"]
            expr += f" - {m!r}" if isinstance(m, (int, float)) else f" - {qml_name(m)}"
        if "plus" in leaf:
            for a in added(leaf):
                expr += f" + {a!r}" if isinstance(a, (int, float)) else f" + {qml_name(a)}"
        if "times" in leaf:
            t = leaf["times"]
            expr = f"({expr}) * {t!r}" if isinstance(t, (int, float)) else f"({expr}) * {qml_name(t)}"
        leaf["_qml"] = expr


def qml_literal(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return repr(value)
    return json.dumps(value)


def qml_type(value):
    if isinstance(value, bool):
        return "bool"
    if isinstance(value, int):
        return "int"
    if isinstance(value, float):
        return "real"
    if isinstance(value, str):
        return "string"
    return "var"


def camel(*parts):
    first, *rest = parts
    return first + "".join(p[:1].upper() + p[1:] for p in rest)


def generate(data):
    out = [
        "pragma Singleton",
        "// GENERATED by ui/tools/gen-tokens.py from ui/tokens/tokens.json. Do not edit.",
        "import QtQml",
        "",
        "QtObject {",
        f"    readonly property int version: {data['version']}",
    ]
    for group, body in data.items():
        if group in ("version", "_note"):
            continue
        if group == "color":
            for appearance, roles in body.items():
                out.append("")
                out.append(f"    // color roles, {appearance} appearance")
                out.append(f"    readonly property var {camel('color', appearance)}: ({{")
                items = list(roles.items())
                for i, (role, leaf) in enumerate(items):
                    # A colour role is a plain value: a size mark would be dropped here without a word.
                    for mark in ("density", "textScale"):
                        if mark in leaf:
                            raise SystemExit(f"tokens.json: color.{appearance}.{role}: a colour takes no \"{mark}\" mark")
                    comma = "," if i < len(items) - 1 else ""
                    out.append(f"        {role}: {qml_literal(leaf['value'])}{comma}  // {leaf['source']}")
                out.append("    })")
            continue
        out.append("")
        for name, leaf in body.items():
            if not is_leaf(leaf):
                raise SystemExit(f"tokens.json: {group}.{name} is not a {{value, source}} leaf")
            v = leaf["value"]
            expr = leaf.get("_qml", qml_literal(v))
            typ = qml_type(v)
            # Optional leaf keys make a token follow an Appearance setting (Settings > Accessibility > Display, Appearance):
            #   "textScale": true        the size is scaled by Appearance.textScale and rounded (Text Size)
            #   "density": true          the size is scaled by Appearance.densityScale and rounded (Density, cahier R-5.4.2)
            #   "density": "hit"         the same, never under density.minHit: a hit target (R-5.4.3)
            #   "density": "row"         the same, never under a line of Body text: a list's row that was under 24 already
            #   "density": "lines"       the same, never under a line of Body text, a line of Callout text and spacing.xs above and
            #                            below: a list's row of two lines, which follow Text Size (R-5.4.2)
            #   "density": "icon"        the same, never under the symbol grid's 16 (control.toolIconCompactSize)
            #   "increaseContrast": V    the value is V while Appearance.increaseContrast is on (Increase Contrast)
            if leaf.get("textScale") and leaf.get("density"):
                raise SystemExit(f"tokens.json: {group}.{name}: text follows textScale, never density (docs/design-system.md § 3)")
            if leaf.get("textScale"):
                expr = f"Math.round({expr} * Appearance.textScale)"
                typ = "int"
            if leaf.get("density") not in (None, True, "hit", "row", "lines", "icon"):
                raise SystemExit(f"tokens.json: {group}.{name}: \"density\" is true, \"hit\", \"row\", \"lines\" or \"icon\"")
            # The plugin's constants (generate_plugin) are the raw values: a density token there would draw one size in the
            # shell and another in the compositor's titlebars.
            if leaf.get("density") and group in PLUGIN_GROUPS:
                raise SystemExit(f"tokens.json: {group}.{name}: the compositor plugin reads {group}.* as constants; no density mark")
            if leaf.get("density"):
                if not isinstance(v, int) or isinstance(v, bool):
                    raise SystemExit(f"tokens.json: {group}.{name}: a density token is a whole number of pixels")
                expr = f"Math.round({expr} * Appearance.densityScale)"
                floor = {"hit": "densityMinHit", "row": "typographyBodyLineHeight",
                         "lines": "typographyBodyLineHeight + typographyCalloutLineHeight + 2 * spacingXs", "icon": "controlToolIconCompactSize"}.get(leaf["density"])
                if floor:
                    expr = f"Math.max({floor}, {expr})"
                typ = "int"
            if "increaseContrast" in leaf:
                expr = f"Appearance.increaseContrast ? {qml_literal(leaf['increaseContrast'])} : {expr}"
            out.append(f"    // {leaf['source']}")
            out.append(f"    readonly property {typ} {camel(group, name)}: {expr}")
    out.append("}")
    return "\n".join(out) + "\n"


def cpp_constant(group, name, value):
    """One C++ constant of a plugin token: kGroupName, int / double / 0xRRGGBB colour, a list of equal-length integer lists
    (the tiling zones, `int k[][N]`), a list of numbers (a curve's control points, `double k[]`) or a list of strings
    (`std::string_view k[]`)."""
    ident = "k" + camel(group, name)[:1].upper() + camel(group, name)[1:]
    if isinstance(value, list) and value and all(isinstance(row, list) and row and all(type(n) is int for n in row) for row in value):
        width = len(value[0])
        if any(len(row) != width for row in value):
            raise SystemExit(f"tokens.json: {group}.{name}: the integer lists of a plugin token have one length")
        rows = ", ".join("{" + ", ".join(str(n) for n in row) + "}" for row in value)
        return f"inline constexpr int {ident}[][{width}] = {{{rows}}};"
    if isinstance(value, list) and value and all(type(n) in (int, float) for n in value):
        items = ", ".join(repr(float(n)) for n in value)
        return f"inline constexpr double {ident}[] = {{{items}}};"
    if isinstance(value, list) and value and all(isinstance(text, str) and re.fullmatch(r"[a-z0-9-]+", text) for text in value):
        items = ", ".join(json.dumps(text) for text in value)
        return f"inline constexpr std::string_view {ident}[] = {{{items}}};"
    if isinstance(value, bool):
        return f"inline constexpr bool {ident} = {'true' if value else 'false'};"
    if isinstance(value, int):
        return f"inline constexpr int {ident} = {value};"
    if isinstance(value, float):
        return f"inline constexpr double {ident} = {value!r};"
    if isinstance(value, str) and re.fullmatch(r"#[0-9A-Fa-f]{6}", value):
        return f"inline constexpr uint32_t {ident} = 0x{value[1:].upper()};"
    raise SystemExit(f"tokens.json: {group}.{name}: a plugin token is a number, a #rrggbb colour, a list of integer lists, a list of numbers or a list of ids")


def generate_plugin(data):
    out = [
        "#pragma once",
        "",
        "// GENERATED by ui/tools/gen-tokens.py from ui/tokens/tokens.json. Do not edit.",
        "// The design tokens the compositor plugin draws with (read by core/Theme.hpp; no Hyprland include).",
        "",
        "#include <cstdint>",
        "#include <string_view>",
        "",
        "namespace gf::theme::tokens {",
    ]
    for group in PLUGIN_GROUPS:
        body = data.get(group)
        if not isinstance(body, dict):
            raise SystemExit(f"tokens.json: plugin group {group} is missing")
        for name, leaf in body.items():
            if not is_leaf(leaf):
                raise SystemExit(f"tokens.json: {group}.{name} is not a {{value, source}} leaf")
            out.append(f"    // {leaf['source']}")
            out.append(f"    {cpp_constant(group, name, leaf['value'])}")
    for path in PLUGIN_TOKENS:
        first, *inner, name = path.split(".")
        group = first + "".join(part[:1].upper() + part[1:] for part in inner)  # color.brand.forest: kColorBrandForest
        leaf = leaf_at(data, path)
        out.append(f"    // {leaf['source']}")
        out.append(f"    {cpp_constant(group, name, leaf['value'])}")
    out.append("} // namespace gf::theme::tokens")
    return "\n".join(out) + "\n"


def accent_names(data):
    """The accent names in Accent.js order: multicolor, then the roles of color.accentLight without a "Text" suffix."""
    light = data["color"]["accentLight"]
    dark = data["color"]["accentDark"]
    names = [n for n in light if not n.endswith("Text")]
    if [n for n in dark if not n.endswith("Text")] != names:
        raise SystemExit("tokens.json: color.accentLight and color.accentDark name different accents")
    return ["multicolor"] + names


def generate_portal(data):
    color = data["color"]
    rows = []
    for name in accent_names(data):
        if name == "multicolor":
            light, dark = color["light"]["accent"], color["dark"]["accent"]
        else:
            light, dark = color["accentLight"][name], color["accentDark"][name]
        for leaf in (light, dark):
            if not re.fullmatch(r"#[0-9A-Fa-f]{6}", str(leaf["value"])):
                raise SystemExit(f"tokens.json: accent {name}: a portal accent is a #rrggbb colour")
        rows.append(f'    {{"{name}", 0x{light["value"][1:].upper()}, 0x{dark["value"][1:].upper()}}},  // {light["source"]}')
    out = [
        "#pragma once",
        "",
        "// GENERATED by ui/tools/gen-tokens.py from ui/tokens/tokens.json. Do not edit.",
        "// The accent colours the Settings portal backend publishes (ADR-0035 D-8): name, light and dark appearance, 0xRRGGBB.",
        "",
        "#include <cstdint>",
        "",
        "namespace grassfield::portal::tokens {",
        "",
        "struct Accent {",
        "    const char *name;",
        "    uint32_t light;",
        "    uint32_t dark;",
        "};",
        "",
        "inline constexpr Accent kAccents[] = {",
        *rows,
        "};",
        "",
        "} // namespace grassfield::portal::tokens",
    ]
    return "\n".join(out) + "\n"


def generate_qt_theme(data):
    """The palette tokens of the Qt platform-theme plugin (ADR-0054, packaging/qt-platform-theme): the neutrals and opacities of
    each appearance and every accent with its text colour and dark selection, as 0xRRGGBB and numbers; the plugin composes the
    opaque palette from them as the generated GTK themes do (ui/tools/gen-gtk-themes.py)."""
    color, material = data["color"], data["material"]

    def hex6(leaf):
        if not re.fullmatch(r"#[0-9A-Fa-f]{6}", str(leaf["value"])):
            raise SystemExit("tokens.json: a Qt palette colour is a #rrggbb colour")
        return "0x" + leaf["value"][1:].upper()

    neutrals = []
    for appearance, accents, suffix in (("light", "accentLight", "Light"), ("dark", "accentDark", "")):
        c = color[appearance]
        fill_opacity = material["fillOpacity" + ("Light" if appearance == "light" else "")]["value"]
        separator_opacity = material["separatorOpacity" + ("Light" if appearance == "light" else "")]["value"]
        neutrals.append(
            f"inline constexpr Neutrals k{appearance.capitalize()}{{{hex6(c['windowBackground'])}, {hex6(c['windowBackground'])}, "
            f"{hex6(c['text'])}, {hex6(c['windowTextSecondary'])}, {hex6(c['fieldPlaceholder'])}, {hex6(c['fill'])}, "
            f"{hex6(c['hover'])}, {hex6(c['materialBorder'])}, {hex6(c['separator'])}, {hex6(c['inactiveSelection'])}, "
            f"{hex6(color[accents]['blue'])}, {hex6(c['groupFill'])}, {fill_opacity}, {material['borderOpacity']['value']}, "
            f"{material['borderOpacity']['increaseContrast']}, "
            f"{material['hoverOpacity']['value']}, {separator_opacity}, {data['files']['stripeOpacity']['value']}}};")
    rows = []
    for name in accent_names(data):
        if name == "multicolor":
            light, light_text = color["light"]["accent"], color["light"]["accentText"]
            dark, dark_text = color["dark"]["accent"], color["dark"]["accentText"]
        else:
            light, light_text = color["accentLight"][name], color["accentLight"][name + "Text"]
            dark, dark_text = color["accentDark"][name], color["accentDark"][name + "Text"]
        selection, selection_text = color["selectionDark"][name], color["selectionDark"][name + "Text"]
        rows.append(f'    {{"{name}", {hex6(light)}, {hex6(light_text)}, {hex6(dark)}, {hex6(dark_text)}, {hex6(selection)}, '
                    f'{hex6(selection_text)}}},')
    out = [
        "#pragma once",
        "",
        "// GENERATED by ui/tools/gen-tokens.py from ui/tokens/tokens.json. Do not edit.",
        "// The palette of the Qt platform-theme plugin (ADR-0054): the neutrals of each appearance (color.light / color.dark, the",
        "// material opacities) and every accent of Accent.js with its text colour and its dark selection (color.selectionDark).",
        "",
        "#include <cstdint>",
        "",
        "namespace grassfield::qttheme::tokens {",
        "",
        "struct Neutrals {",
        "    uint32_t window;            // windowBackground: the window ground, the Grassfield apps' (owner decision Q-48)",
        "    uint32_t base;              // windowBackground: views, lists, fields' surroundings",
        "    uint32_t text;",
        "    uint32_t textSecondary;     // windowTextSecondary",
        "    uint32_t placeholder;       // fieldPlaceholder",
        "    uint32_t fill;              // the control fill colour, laid at fillOpacity",
        "    uint32_t hover;",
        "    uint32_t border;            // materialBorder, laid at borderOpacity",
        "    uint32_t separator;         // laid at separatorOpacity",
        "    uint32_t inactiveSelection; // a window that is not active (R-4.1.8)",
        "    uint32_t link;              // one blue in every accent",
        "    uint32_t card;              // groupFill: menus, the lists of combo boxes and tool tips, the ground of the GTK themes' popovers",
        "    double fillOpacity;",
        "    double borderOpacity;",
        "    double borderOpacityContrast; // the same with Increase Contrast",
        "    double hoverOpacity;",
        "    double separatorOpacity;",
        "    double stripeOpacity;       // alternate rows: the fill colour at files.stripeOpacity (Files' list stripes)",
        "};",
        "",
        *neutrals,
        "",
        "struct Accent {",
        "    const char *name;",
        "    uint32_t light;",
        "    uint32_t lightText;",
        "    uint32_t dark;",
        "    uint32_t darkText;",
        "    uint32_t selectionDark;",
        "    uint32_t selectionDarkText;",
        "};",
        "",
        "inline constexpr Accent kAccents[] = {",
        *rows,
        "};",
        "",
        "} // namespace grassfield::qttheme::tokens",
    ]
    return "\n".join(out) + "\n"


def symbol_outline(name):
    """The outline of a symbol (path data of absolute M, L, C and Z, what branding/glyphs/build.py writes), as the steps of a QPainterPath:
    one row of a command (0 move, 1 line, 2 curve, 3 close) and six numbers each."""
    svg = (SYMBOLS / f"{name}.svg").read_text()
    found = re.findall(r' d="([^"]+)"', svg)
    if len(found) != 1 or 'viewBox="0 0 24 24"' not in svg:
        raise SystemExit(f"{name}.svg: one outline in a box of 24 is expected")
    rows = []
    for command, text in re.findall(r"([A-Za-z])([^A-Za-z]*)", found[0]):
        numbers = re.findall(r"-?\d+(?:\.\d+)?", text)
        size = {"M": 2, "L": 2, "C": 6, "Z": 0}.get(command)
        if size is None:
            raise SystemExit(f"{name}.svg: the command {command} is not read here")
        for i in range(0, max(len(numbers), 1), max(size, 1)):
            rows.append("    {" + ", ".join([str("MLCZ".index(command)), *numbers[i:i + size]] + ["0"] * (6 - size)) + "},")
    return rows


def generate_qt_style(data):
    """The tokens of the Qt widget style (ADR-0129, packaging/qt-platform-theme/style): the sizes, radii and opacities of the controls, the inks of
    each appearance, every accent with the horizon line's colour, and the outlines of the symbols the controls wear."""
    color, material, control = data["color"], data["material"], data["control"]

    def hex6(leaf):
        if not re.fullmatch(r"#[0-9A-Fa-f]{6}", str(leaf["value"])):
            raise SystemExit("tokens.json: a colour of the Qt style is a #rrggbb colour")
        return "0x" + leaf["value"][1:].upper()

    def level(leaf):
        return f"{{{leaf['value']}, {leaf['increaseContrast']}}}"

    out = [
        "#pragma once",
        "",
        "// GENERATED by ui/tools/gen-tokens.py from ui/tokens/tokens.json and branding/icons/symbolic/16. Do not edit.",
        "// The Qt widget style (ADR-0129): what its controls are drawn with (docs/design-system.md sections 12.6 to 12.8 and 12.22). Each name",
        "// is followed by its token.",
        "",
        "#include <cstdint>",
        "",
        "namespace grassfield::qtstyle::tokens {",
        "",
        "// A value, and the one it has with Increase Contrast.",
        "struct Level {",
        "    double normal;",
        "    double contrast;",
        "};",
        "",
    ]
    for name, path in QT_STYLE_NUMBERS.items():
        number = leaf_at(data, path)["value"]
        out.append(f"inline constexpr {'double' if isinstance(number, float) else 'int'} {name} = {number}; // {path}")
    for name, path in QT_STYLE_LEVELS.items():
        out.append(f"inline constexpr Level {name}{level(leaf_at(data, path))}; // {path}")
    curve = leaf_at(data, "motion.curveStandard")["value"]
    out.append(f"inline constexpr double curveStandard[] = {{{', '.join(str(v) for v in curve[:4])}}}; // motion.curveStandard: the two control points")
    out += [
        "",
        "// The inks of an appearance, each laid over what is under it at an opacity.",
        "struct Appearance {",
        "    uint32_t text;",
        "    uint32_t textSecondary;     // windowTextSecondary",
        "    uint32_t textOnFill;        // textSecondary: quieter text on a track, where windowTextSecondary is too faint (A2)",
        "    uint32_t fill;",
        "    uint32_t hover;",
        "    uint32_t border;            // materialBorder",
        "    uint32_t separator;",
        "    uint32_t shadow;",
        "    uint32_t knob;",
        "    uint32_t knobPressed;",
        "    uint32_t chip;              // chipFill: the pill of a document's tab",
        "    double fillOpacity;",
        "    double inactiveFillOpacity; // what is on in a window that is not active",
        "    Level separatorOpacity;",
        "};",
        "",
    ]
    for appearance, fill, inactive, separator in (("light", "fillOpacityLight", "inactiveFillOpacity", "separatorOpacityLight"),
                                                  ("dark", "fillOpacity", "inactiveFillOpacityDark", "separatorOpacity")):
        c = color[appearance]
        inks = ", ".join(hex6(c[k]) for k in ("text", "windowTextSecondary", "textSecondary", "fill", "hover", "materialBorder", "separator", "shadow", "knob", "knobPressed", "chipFill"))
        out.append(f"inline constexpr Appearance k{appearance.capitalize()}{{{inks}, {material[fill]['value']}, {control[inactive]['value']}, {level(material[separator])}}};")
    out += [
        "",
        "// An accent and its text colour in each appearance, and the horizon line's colour with it (Accent.js accentLine); what it selects with",
        "// (color.selectionDark in the dark appearance).",
        "struct Accent {",
        "    bool dark;",
        "    uint32_t accent;",
        "    uint32_t text;",
        "    uint32_t line;",
        "    uint32_t selection;",
        "};",
        "",
        "inline constexpr Accent kAccents[] = {",
    ]
    for name in accent_names(data):
        for appearance, group in (("light", "accentLight"), ("dark", "accentDark")):
            if name == "multicolor":
                accent, text, line = (color[appearance][k] for k in ("accent", "accentText", "accentLine"))
            else:
                accent, text = color[group][name], color[group][name + "Text"]
                line = color["accentInkLight"].get(name, accent) if appearance == "light" else accent
            selection = accent if appearance == "light" else color["selectionDark"][name]
            out.append(f"    {{{'true' if appearance == 'dark' else 'false'}, {hex6(accent)}, {hex6(text)}, {hex6(line)}, {hex6(selection)}}}, // {name}, {appearance}")
    out += [
        "};",
        "",
        "// The symbols (Grassfield Glyphs, ADR-0122) in their box of kMarkGrid: a command (0 move, 1 line, 2 curve, 3 close) and its points.",
        "inline constexpr int kMarkGrid = 24;",
        "struct Step {",
        "    int command;",
        "    double x1, y1, x2, y2, x3, y3;",
        "};",
        "",
    ]
    for name in QT_STYLE_MARKS:
        constant = "k" + "".join(part.capitalize() for part in name.split("-"))
        out += [f"inline constexpr Step {constant}[] = {{", *symbol_outline(name), "};"]
    out += ["", "} // namespace grassfield::qtstyle::tokens"]
    return "\n".join(out) + "\n"


def generate_cursors(data):
    """The cursor group as shell assignments (cursor_<snake_name>='value'; a list is one space-separated word list)."""
    out = [
        "# GENERATED by ui/tools/gen-tokens.py from ui/tokens/tokens.json (the cursor group). Do not edit.",
        "# Sourced by branding/cursors/build.sh (ADR-0014): the colours, the rim, the arrow, the busy arc and the XCursor sizes of",
        "# the cursor theme, so the script writes no design value of its own. Installed next to it (/usr/share/grassfield/cursors).",
    ]
    for name, leaf in data["cursor"].items():
        if not is_leaf(leaf):
            raise SystemExit(f"tokens.json: cursor.{name}: the cursor group holds leaves only")
        value = leaf["value"]
        if isinstance(value, list):
            value = " ".join(str(v) for v in value)
        value = str(value)
        if "'" in value or "\n" in value:
            raise SystemExit(f"tokens.json: cursor.{name}: a quote or a newline cannot go into tokens.sh")
        snake = re.sub(r"([A-Z])", lambda m: "_" + m.group(1).lower(), name)
        out.append(f"cursor_{snake}='{value}'")
    return "\n".join(out) + "\n"


def generate_plymouth(data):
    """The boot theme's values as shell assignments (plymouth_<snake_name>='value'): the boot group and the three colours it
    draws in (the ground, the lock face's text and shadow), so packaging/plymouth/build.sh writes no design value of its own
    (UI audit 2026-12-09, 10.5)."""
    out = [
        "# GENERATED by ui/tools/gen-tokens.py from ui/tokens/tokens.json (the boot group, session.ground, color.dark). Do not edit.",
        "# Sourced by packaging/plymouth/build.sh (ADR-0042): the sizes of the entry, the lock glyph, the mark and the busy arc,",
        "# and the colours, so the script writes no design value of its own.",
    ]
    values = [("ground", data["session"]["ground"]["value"]), ("text", data["color"]["dark"]["text"]["value"]),
              ("shadow", data["color"]["dark"]["shadow"]["value"])]
    for name, leaf in data["boot"].items():
        if name.startswith("_"):
            continue
        if not is_leaf(leaf):
            raise SystemExit(f"tokens.json: boot.{name}: the boot group holds leaves only")
        values.append((name, leaf["value"]))
    for name, value in values:
        value = str(value)
        if not re.fullmatch(r"[#A-Za-z0-9.]+", value):
            raise SystemExit(f"tokens.json: boot.{name}: only a number or a colour can go into tokens.sh")
        snake = re.sub(r"([A-Z])", lambda m: "_" + m.group(1).lower(), name)
        out.append(f"plymouth_{snake}='{value}'")
    return "\n".join(out) + "\n"


# Provenance (audit GF-095): every token says where its value comes from, with a pointer a reviewer can follow: the F1
# reference analysis, a spec, an ADR, a test, the master prompt or an audit. A bare "estimate" is not a source.
REPO = UI.parent
F1 = REPO / "docs" / "testing" / "f1-reference-gaps.md"
PATH_CITE = re.compile(r"(?<![\w./-])(?:docs|tests)/[A-Za-z0-9_./-]+\.(?:md|py|qml|sh|json)")
ADR_CITE = re.compile(r"ADR-(\d{4})")
# Provenance kept in the maintainers' private repository (design audits, the master prompt). A source may cite them; where the
# file is not in this checkout (the public repository) the pointer is accepted, not followed, and main() says so once.
PRIVATE_PATHS = ("docs/audits/", "docs/master-prompt.md", "docs/STATE.md", "docs/STATE-history.md", "docs/legal/visual-review.md", "branding/concepts/")
private_skipped = set()


def is_private(path):
    return path.startswith(PRIVATE_PATHS)
# A section pointer has one form: `<file> \u00a7 <section>` (docs/**.md or master-prompt), ended by ";" or "]".
SECTION_START = re.compile(r"(?<![\w./-])(docs/[A-Za-z0-9_./-]+\.md|master-prompt) \u00a7 (?=\S)")  # anchored path, one plain space, then text


def section_cites(source):
    """(file, section text) of every `<file> \u00a7 <section>` of a source. A section ends at ";", "[", "]" or where the next pointer starts."""
    starts = list(SECTION_START.finditer(source))
    cites = []
    for i, m in enumerate(starts):
        end = len(source)
        for stop in (";", "[", "]"):
            at = source.find(stop, m.end())
            if at >= 0:
                end = min(end, at)
        if i + 1 < len(starts):
            end = min(end, starts[i + 1].start())
        cites.append((m.group(1), source[m.end():end]))
    return cites
# `ADR-0016 section 5`: the number of a numbered heading of that ADR.
ADR_SECTION_CITE = re.compile(r"ADR-(\d{4}) section (\d+(?:\.\d+)?)")


def headings_of(path):
    """Heading names (## and ###) of a markdown file, lower-case, the parenthetical tail dropped, and their numbers ('5.5')."""
    names, numbers = [], set()
    for line in path.read_text().splitlines():
        m = re.match(r"#{1,4} (.+)", line)
        if not m:
            continue
        text = m.group(1).strip()
        number = re.match(r"(\d+(?:\.\d+)?)\.?(?:\s|$)", text)
        if number:
            numbers.add(number.group(1))
        names.append(re.sub(r"\s*\(.*$", "", text).strip().lower())
    return names, numbers


def f1_headings():
    return headings_of(F1)[0]


def section_resolves(text, headings):
    """'Window chrome, Dock and Menus and popovers' must be made of real headings (longest first), joined by ', ' or ' and '."""
    rest = re.sub(r"\s*\(.*?\)", "", text).strip().lower()
    by_length = sorted(headings, key=len, reverse=True)
    while rest:
        for name in by_length:
            if not rest.startswith(name):
                continue
            tail = rest[len(name):]
            if tail == "":
                rest = ""
                break
            separator = re.match(r"^(?:,\s*| and )", tail)
            if separator:  # a name is followed by a separator or nothing: not by more letters ("Menu barDock")
                rest = tail[separator.end():]
                break
        else:
            return False
    return True


def source_problems(source, headings):
    """Why a token source is not a followable pointer (empty list: it is)."""
    problems = []
    cited = False
    for path in PATH_CITE.findall(source):
        cited = True
        if not (REPO / path).exists():
            if is_private(path):
                private_skipped.add(path)
                continue
            problems.append("cites %s, which does not exist" % path)
    for number in ADR_CITE.findall(source):
        cited = True
        if not list((REPO / "docs" / "decisions").glob("ADR-%s*" % number)):
            problems.append("cites ADR-%s, which does not exist" % number)
    for number, section in ADR_SECTION_CITE.findall(source):
        files = list((REPO / "docs" / "decisions").glob("ADR-%s*" % number))
        if files and section not in headings_of(files[0])[1]:
            problems.append("cites section %s of ADR-%s, which has no such numbered heading" % (section, number))
    for path, section in section_cites(source):
        cited = True
        while section.count(")") > section.count("("):  # the ")" that closes a sentence around the pointer
            section = section[:section.rindex(")")]
        section = section.strip()
        target = REPO / ("docs/master-prompt.md" if path == "master-prompt" else path)
        if not target.exists():
            if is_private(str(target.relative_to(REPO))):
                private_skipped.add(str(target.relative_to(REPO)))
            continue  # reported above as a missing path
        names, numbers = headings_of(target)
        if path.endswith("f1-reference-gaps.md"):
            ok = section_resolves(section, names)
        elif path == "master-prompt":
            # `5.5`, then end or a separator: not `5.5.9`, not `5.5x`.
            lead = re.match(r"(\d+(?:\.\d+)?)(?:$|[\s:;,)\]])", section)
            ok = bool(lead) and lead.group(1) in numbers
        else:
            ok = section.lower() in names  # the whole heading, not a prefix of it
        if not ok:
            problems.append("cites '%s \u00a7 %s', which is not a heading of that file" % (path, section))
    # Any section sign must belong to a well-formed `<file> \u00a7 <section>` pointer (one plain space each side of the sign, a
    # full docs path or master-prompt): `ui.md \u00a7Nope`, `master-prompt \u00a79.9` and a no-break space do not slip through
    # because the source also holds another valid pointer. `master-prompt section 9.9` is the wrong form for the master prompt.
    well_formed = {m.end() - 2 for m in SECTION_START.finditer(source)}
    for at, ch in enumerate(source):
        if ch == "\u00a7" and at not in well_formed:
            problems.append("has a section sign that is not part of a `<docs path or master-prompt> \u00a7 <section>` pointer (near '%s')" % source[max(0, at - 24):at + 24].replace("\u00a0", "<nbsp>"))
    if re.search(r"master-prompt\s+(?:section|sec\b)", source):
        problems.append("cites the master prompt as `section`: write `master-prompt \u00a7 <n.n>`")
    # A declared estimate: no reference covers the value, and the source says what it is and why ("estimate: a pressed light
    # darkens by this much": a role, not a bare word). A bare "estimate" is still not a source.
    declared_estimate = re.match(r"estimate: \S+(?:\s+\S+){3,}", source) is not None
    if not cited and not declared_estimate:
        problems.append("has no pointer (f1-reference-gaps section, spec, ADR or test) and is not a declared estimate with a reason")
    return problems


def provenance_errors(data):
    headings = f1_headings()
    errors = []

    def walk(node, path):
        if is_leaf(node):
            # No group is exempt, the plugin groups included (their sources are copied into the generated header).
            for problem in source_problems(str(node.get("source", "")), headings):
                errors.append(".".join(path) + " " + problem)
            return
        if isinstance(node, dict):
            for key, child in node.items():
                if not key.startswith("_") and isinstance(child, dict):
                    walk(child, path + [key])

    walk(data, [])
    return errors


def main():
    data = json.loads(SRC.read_text())
    resolve_refs(data)
    unsourced = provenance_errors(data)
    if private_skipped:
        print("gen-tokens: note: %d cited private provenance file(s) are not in this checkout (public repository); those pointers are not followed" % len(private_skipped), file=sys.stderr)
    if unsourced:
        print("gen-tokens: token sources that are not followable pointers:\n  " + "\n  ".join(unsourced), file=sys.stderr)
        return 1
    outputs = ((DST, generate(data), "ui/Grassfield/Ui/Tokens.qml"), (PLUGIN_DST, generate_plugin(data), "compositor/src/core/ThemeTokens.hpp"),
               (PORTAL_DST, generate_portal(data), "apps/portal-settings/src/PaletteTokens.hpp"),
               (QT_THEME_DST, generate_qt_theme(data), "packaging/qt-platform-theme/src/QtPaletteTokens.hpp"),
               (QT_STYLE_DST, generate_qt_style(data), "packaging/qt-platform-theme/style/QtStyleTokens.hpp"),
               (CURSOR_DST, generate_cursors(data), "branding/cursors/tokens.sh"),
               (PLYMOUTH_DST, generate_plymouth(data), "packaging/plymouth/tokens.sh"))
    if "--check" in sys.argv[1:]:
        stale = [label for path, text, label in outputs if not path.exists() or path.read_text() != text]
        for label in stale:
            print(f"gen-tokens: {label} is stale; run ui/tools/gen-tokens.py", file=sys.stderr)
        if stale:
            return 1
        print("gen-tokens: up to date")
        return 0
    for path, text, label in outputs:
        path.write_text(text)
        print(f"gen-tokens: wrote {label}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
