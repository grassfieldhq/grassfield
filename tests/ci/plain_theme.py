#!/usr/bin/env python3
"""Plain's colours in the Grassfield session are Grassfield's (packaging/plain/{light,dark}/colors.toml, packaging/bin/grassfield-plain).

  python3 -I tests/ci/plain_theme.py

Each colour is the token named here (ui/tokens/tokens.json), every ink reads at 4.5:1 on the window's paper, and `mode` says the
appearance (Plain draws a light theme's shadows and tints by it)."""
import json
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOKENS = {
    "light": {"accent": "color.light.accent", "selection": "color.light.inactiveSelection", "muted": "color.light.windowTextSecondary",
              "background": "color.light.windowBackground", "dark_background": "color.light.sidebarFill",
              "darker_background": "color.light.listFooterFill", "lighter_background": "color.light.groupFill",
              "foreground": "color.light.text", "dark_foreground": "color.light.windowTextSecondary",
              "light_foreground": "color.light.textSecondary", "bright_foreground": "color.light.text",
              "red": "color.accentLight.red", "orange": "color.accentLight.orange", "yellow": "color.accentInkLight.yellow",
              "green": "color.light.accent", "cyan": "color.brand.lake", "blue": "color.accentLight.blue",
              "magenta": "color.accentLight.purple", "brown": "color.brand.ochre"},
    "dark": {"accent": "color.dark.accent", "selection": "color.dark.inactiveSelection", "muted": "color.dark.windowTextSecondary",
             "background": "color.dark.windowBackground", "dark_background": "color.dark.sidebarFill",
             "darker_background": "color.dark.materialTint", "lighter_background": "color.dark.groupFill",
             "foreground": "color.dark.text", "dark_foreground": "color.dark.windowTextSecondary",
             "light_foreground": "color.dark.textSecondary", "bright_foreground": "color.dark.text",
             "red": "color.accentDark.red", "orange": "color.accentDark.orange", "yellow": "color.accentDark.yellow",
             "green": "color.accentDark.green", "cyan": "color.dark.accentLine", "blue": "color.accentDark.blue",
             "magenta": "color.accentDark.purple", "brown": "color.brand.gold"},
}
INKS = ("accent", "muted", "foreground", "dark_foreground", "light_foreground", "bright_foreground", "red", "orange", "yellow", "green",
        "cyan", "blue", "magenta", "brown")


def luminance(colour):
    channels = [int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    channels = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]


def contrast(a, b):
    high, low = sorted((luminance(a), luminance(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


def main():
    tokens = json.loads((ROOT / "ui/tokens/tokens.json").read_text(encoding="utf-8"))
    problems = []
    for look, names in TOKENS.items():
        theme = tomllib.loads((ROOT / "packaging/plain" / look / "colors.toml").read_text(encoding="utf-8"))
        if theme.pop("mode", None) != look:
            problems.append("%s: mode is not %r" % (look, look))
        if set(theme) != set(names):
            problems.append("%s: the keys are %s, expected %s" % (look, sorted(theme), sorted(names)))
            continue
        for key, name in names.items():
            value = tokens
            for part in name.split("."):
                value = value[part]
            if theme[key].upper() != value["value"].upper():
                problems.append("%s: %s is %s, the token %s is %s" % (look, key, theme[key], name, value["value"]))
        for key in INKS:
            ratio = contrast(theme[key], theme["background"])
            if ratio < 4.5:
                problems.append("%s: %s reads at %.2f:1 on the background, at least 4.5:1" % (look, key, ratio))
    for p in problems:
        print("plain_theme: " + p)
    print("plain_theme: %s" % ("%d problem(s)" % len(problems) if problems else "both appearances are the tokens', readable"))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
