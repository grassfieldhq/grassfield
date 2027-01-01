#!/usr/bin/env python3
"""Files, Settings and the Viewer wear Grassfield's own app icons (cahier des charges R-4.9.1, R-4.9.3, decision Q-12).

  python3 -I tests/ci/app_tiles.py

branding/icons/apps/org.grassfield.{Files,Settings,Preview}.svg: one rounded-square tile, a ground made of the brand palette's colours
only (ui/tokens/tokens.json color.brand), one light from the top, two planes of Mist, and a white glyph that holds 3:1 on the ground,
under the light and over both planes. No Grassfield app takes a drawing of the pack instead (packaging/arch/icons-aliases.txt).
And no artwork of branding/ keeps a colour that palette v2 retired (decision Q-16): the icons and the brand board show the palette of the tokens.
No drawing of branding/ hides a part with a clip, a mask or a filter: Qt applies none, and the part shows in the Dock."""
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SVG = "{http://www.w3.org/2000/svg}"
APPS = ("Files", "Settings", "Preview")
VIEW_BOX = "4.571 4.571 118.857 118.857"
# The greens and the ink before palette v2 (cahier des charges Q-16, R-5.5.1).
RETIRED = re.compile("#(?:26763F|195E3F|4FB36B|101915)", re.I)
# What Qt's SVG renderer (SVG Tiny 1.2) leaves out.
UNDRAWN = re.compile("<(?:clipPath|mask|filter)|clip-path=")


def rgb(colour):
    return [int(colour[i:i + 2], 16) for i in (1, 3, 5)]


def white_over(colour, alpha):
    return [c + (255 - c) * alpha for c in colour]


def contrast_with_white(colour):
    channels = [c / 255 for c in colour]
    channels = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 1.05 / (0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2] + 0.05)


def check(name, palette):
    problems = []
    path = ROOT / "branding/icons/apps" / ("org.grassfield.%s.svg" % name)
    root = ET.fromstring(path.read_text(encoding="utf-8"))
    gradients = {g.get("id"): g.findall(SVG + "stop") for g in root.iter(SVG + "linearGradient")}
    ground = [stop.get("stop-color") for stop in gradients.get("ground", [])]
    if len(ground) != 2 or any(c.upper() not in palette for c in ground):
        problems.append("%s: the ground %s is not made of the brand palette" % (name, ground))
        return problems
    light = [float(stop.get("stop-opacity", "1")) for stop in gradients.get("light", [])]
    if len(light) != 2 or light[1] != 0 or not 0 < light[0] <= 0.2:
        problems.append("%s: not one light from the top (%s)" % (name, light))
    planes = [g for g in root.iter(SVG + "g") if g.get("id") == "mist"]
    alpha = float(planes[0].get("fill-opacity", "1")) if len(planes) == 1 else 0
    if len(planes) != 1 or len(planes[0].findall(SVG + "path")) != 2 or planes[0].get("fill") != "#FFFFFF":
        problems.append("%s: not two planes of Mist" % name)
    for where, colour in (("top", white_over(rgb(ground[0]), light[0] if light else 0)),
                          ("bottom", white_over(white_over(rgb(ground[1]), alpha), alpha)),
                          ("top's colour under both planes", white_over(white_over(rgb(ground[0]), alpha), alpha))):
        ratio = contrast_with_white(colour)
        if ratio < 3:
            problems.append("%s: the white glyph reads at %.2f:1 on the %s of its tile, at least 3:1" % (name, ratio, where))
    if not any(r.get("width") == "104" and r.get("rx") == "23.4" for r in root.iter(SVG + "rect")):
        problems.append("%s: not the tile of the own icons (104 px, radius 23.4)" % name)
    return problems


def main():
    tokens = json.loads((ROOT / "ui/tokens/tokens.json").read_text(encoding="utf-8"))
    palette = {v["value"].upper() for v in tokens["color"]["brand"].values()}
    problems = [p for name in APPS for p in check(name, palette)]
    aliases = (ROOT / "packaging/arch/icons-aliases.txt").read_text(encoding="utf-8")
    problems += ["%s takes a drawing of the pack (icons-aliases.txt)" % a for a in re.findall(r"^(org\.grassfield\.\S+)", aliases, re.M)]
    # Every own icon fills the same share of its box as the pack's (ADR-0040, amendment of 2026-12-24): one that kept the whole 128 grid
    # was smaller than its neighbours in the Dock, Apps and Search (audit of January 2027, VQ-001).
    for path in sorted((ROOT / "branding/icons/apps").glob("*.svg")):
        box = ET.fromstring(path.read_text(encoding="utf-8")).get("viewBox")
        if box != VIEW_BOX:
            problems.append("%s: viewBox %s, not the own icons' %s" % (path.name, box, VIEW_BOX))
    for path in sorted((ROOT / "branding").rglob("*")):
        if path.suffix in (".svg", ".html", ".md"):
            problems += ["%s keeps %s, a colour palette v2 retired" % (path.relative_to(ROOT), c)
                         for c in sorted(set(RETIRED.findall(path.read_text(encoding="utf-8"))))]
    # Qt draws the icons of the Dock and applies none of these: what they hide would show.
    for path in sorted((ROOT / "branding").rglob("*.svg")):
        problems += ["%s uses %s, which Qt does not apply: end the shape itself" % (path.relative_to(ROOT), c)
                     for c in sorted(set(UNDRAWN.findall(path.read_text(encoding="utf-8"))))]
    for p in problems:
        print("app_tiles: " + p)
    print("app_tiles: %s" % ("%d problem(s)" % len(problems) if problems else "Files, Settings and the Viewer have their own tiles; every own icon is the same size"))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
