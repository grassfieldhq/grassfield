#!/usr/bin/env python3
"""Every symbol is drawn on Grassfield's grid: 24 units, two weights, round caps and joins (R-4.9.2).

  python3 -I tests/ci/icon_strokes.py             check every symbol set listed in SETS, exit 1 on any problem
  python3 -I tests/ci/icon_strokes.py --selftest  the scanner on fixed samples, with negative controls

The scale (docs/cahier-des-charges.md R-4.9.2; docs/design-system.md, Iconography; ADR-0068, re-derived in lot 4): a grid of
24 units, a stroke of 1.75 at 24 px, two weights (regular 1.75, bold 2.25), round caps and round joins. A width is read in grid
units, the stroke width times 24 over the side of the symbol's square viewBox, so a drawing on 0 0 48 48 strokes at 3.5 or 4.5.

The sets and their weight:
- regular 1.75: branding/icons/symbolic (the shared set, `Icon`), branding/icons/theme/scalable/devices (the icon theme's
  device symbols), apps/preview/qml/icons and apps/screenshot/qml/icons (the two apps' toolbar symbols);
- bold 2.25: ui/Grassfield/Ui/icons-bar (`Icon.heavy`, the menu bar's status items). Each is its branding/icons/symbolic
  twin with only the weight changed, so a symbol is drawn once (R-4.9.2), and every glyph of the set has a twin.

What is read: the SVG tree with the inherited presentation attributes and `style` declarations of the stroke (stroke,
stroke-width, stroke-linecap, stroke-linejoin). A shape whose stroke is none is filled and exempt (the logo, the Wi-Fi bands,
the filled discs). Every stroke width written in a file is the set's weight; every stroked shape has a width, round caps and
round joins (the SVG defaults, width 1, butt caps and miter joins, fail). A transform other than a translation, a non-scaling
stroke, a <style> sheet or an element the scanner does not know fails rather than passing unread.
"""
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
GRID = 24.0
REGULAR = 1.75
BOLD = 2.25
WEIGHTS = {"regular": REGULAR, "bold": BOLD}
# (directory under the repository, weight, directory of the twins or None)
SETS = (
    ("branding/icons/symbolic", "regular", None),
    ("branding/icons/theme/scalable/devices", "regular", None),
    ("apps/preview/qml/icons", "regular", None),
    ("apps/screenshot/qml/icons", "regular", None),
    ("ui/Grassfield/Ui/icons-bar", "bold", "branding/icons/symbolic"),
)
SHAPES = {"path", "rect", "circle", "ellipse", "line", "polyline", "polygon"}
CONTAINERS = {"svg", "g"}
INERT = {"title", "desc", "metadata"}
STROKE = ("stroke", "stroke-width", "stroke-linecap", "stroke-linejoin")
# SVG's initial values; stroke-width None stands for the default 1, never accepted.
INITIAL = {"stroke": "none", "stroke-width": None, "stroke-linecap": "butt", "stroke-linejoin": "miter"}
TRANSLATE = re.compile(r"translate\(\s*[-+0-9.eE]+(?:[\s,]+[-+0-9.eE]+)?\s*\)")
NUMBER = re.compile(r"\s*([-+]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eE][-+]?[0-9]+)?)(px)?\s*")
EPS = 1e-6


def local(tag):
    return tag.rsplit("}", 1)[-1] if isinstance(tag, str) else ""


def grid_unit(viewbox):
    """The size of one grid unit in viewBox units (side / 24), or None when the viewBox is missing or not square."""
    try:
        _, _, w, h = (float(v) for v in re.split(r"[\s,]+", (viewbox or "").strip()))
    except ValueError:
        return None
    if w <= 0 or abs(w - h) > EPS:
        return None
    return w / GRID


def declarations(el):
    """The element's own stroke properties: presentation attributes, then its `style`, which wins."""
    own = {k: el.get(k).strip() for k in STROKE if el.get(k) is not None}
    for decl in (el.get("style") or "").split(";"):
        if ":" in decl:
            k, v = (s.strip() for s in decl.split(":", 1))
            if k in STROKE:
                own[k] = v
    return own


def length(value):
    m = NUMBER.fullmatch(value or "")
    return float(m.group(1)) if m else None


def weight_name(units):
    return next((n for n, w in WEIGHTS.items() if abs(units - w) < EPS), None)


def problems(name, text, weight=REGULAR):
    """Every problem of one symbol against the scale, `weight` being its set's."""
    try:
        root = ET.fromstring(text)
    except ET.ParseError as e:
        return [f"{name}: not readable as SVG ({e})"]
    out = []
    unit = grid_unit(root.get("viewBox"))
    if local(root.tag) != "svg":
        out.append(f"{name}: the root is <{local(root.tag)}>, not <svg>")
    if unit is None:
        out.append(f"{name}: not on the 24 grid (viewBox {root.get('viewBox')!r}; a square viewBox is the grid)")
        unit = 1.0

    def walk(el, inherited):
        tag = local(el.tag)
        if tag in INERT:
            return
        if tag not in SHAPES | CONTAINERS:
            out.append(f"{name}: <{tag}> is not read by this scanner (draw with paths and basic shapes, style with attributes)")
            return
        own = declarations(el)
        props = {**inherited, **own}
        if "stroke-width" in own:
            width = length(own["stroke-width"])
            units = width / unit if width is not None else None
            found = weight_name(units) if units is not None else None
            if units is None:
                out.append(f"{name}: stroke-width {own['stroke-width']!r} is not a length")
            elif found is None:
                out.append(f"{name}: stroke-width {own['stroke-width']} is {units:g} grid units, off the scale "
                           f"(R-4.9.2: regular {REGULAR:g}, bold {BOLD:g})")
            elif abs(units - weight) > EPS:
                out.append(f"{name}: stroke-width {own['stroke-width']} is the {found} weight; this set is drawn at {weight:g}")
        transform = (el.get("transform") or "").strip()
        if transform and not TRANSLATE.fullmatch(transform):
            out.append(f"{name}: <{tag}> transform {transform!r} scales its stroke; only translate() is read")
        if "non-scaling-stroke" in (el.get("vector-effect") or "") + (el.get("style") or ""):
            out.append(f"{name}: <{tag}> has a non-scaling stroke, which leaves the grid")
        if tag in SHAPES and props["stroke"] not in ("none", "transparent"):
            if props["stroke-width"] is None:
                out.append(f"{name}: a stroked <{tag}> without a stroke-width (the SVG default, 1, is off the scale)")
            if props["stroke-linecap"] != "round":
                out.append(f"{name}: a stroked <{tag}> with {props['stroke-linecap']} caps, not round")
            if props["stroke-linejoin"] != "round":
                out.append(f"{name}: a stroked <{tag}> with {props['stroke-linejoin']} joins, not round")
        for child in el:
            walk(child, props)

    walk(root, dict(INITIAL))
    return list(dict.fromkeys(out))


def twin_problems(name, twin, text, twin_dir="branding/icons/symbolic"):
    """A bold symbol: on the scale at the bold weight, and its regular twin with only the weight changed."""
    if twin is None:
        return [f"{name}: no twin in {twin_dir}"]
    out = problems(name, text, BOLD)
    if text != twin.replace(f'stroke-width="{REGULAR:g}"', f'stroke-width="{BOLD:g}"'):
        out.append(f"{name}: not its {twin_dir} twin with only the weight changed (R-4.9.2: one drawing per symbol)")
    return out


def selftest():
    ok = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="1.75" '
          'stroke-linecap="round" stroke-linejoin="round"><path d="M4 12h16"/><circle cx="12" cy="12" r="9"/></svg>')
    bold = ok.replace('stroke-width="1.75"', 'stroke-width="2.25"')
    cases = [
        # (name, svg, weight, passes)
        ("regular", ok, REGULAR, True),
        ("bold", bold, BOLD, True),
        ("bold in a regular set", bold, REGULAR, False),
        ("regular in a bold set", ok, BOLD, False),
        ("the former width 2", ok.replace('stroke-width="1.75"', 'stroke-width="2"'), REGULAR, False),
        ("the former bar width 2.4", ok.replace('stroke-width="1.75"', 'stroke-width="2.4"'), BOLD, False),
        ("too light 1.5", ok.replace('stroke-width="1.75"', 'stroke-width="1.5"'), REGULAR, False),
        ("px suffix", ok.replace('stroke-width="1.75"', 'stroke-width="1.75px"'), REGULAR, True),
        ("not a length", ok.replace('stroke-width="1.75"', 'stroke-width="thin"'), REGULAR, False),
        ("48 grid at 3.5", ok.replace("0 0 24 24", "0 0 48 48").replace('"1.75"', '"3.5"'), REGULAR, True),
        ("48 grid at 4.5, bold", ok.replace("0 0 24 24", "0 0 48 48").replace('"1.75"', '"4.5"'), BOLD, True),
        ("48 grid at 1.75", ok.replace("0 0 24 24", "0 0 48 48"), REGULAR, False),
        ("16 grid at 1.75 * 16 / 24", ok.replace("0 0 24 24", "0 0 16 16").replace('"1.75"', '"1.1666666667"'), REGULAR, True),
        ("no viewBox", ok.replace(' viewBox="0 0 24 24"', ""), REGULAR, False),
        ("viewBox not square", ok.replace("0 0 24 24", "0 0 24 20"), REGULAR, False),
        ("filled", '<svg viewBox="0 0 24 24"><path fill="#000" d="M0 0h4v4z"/></svg>', REGULAR, True),
        ("filled parts of a stroked glyph", ok.replace("<circle", '<circle fill="#000" stroke="none"'), REGULAR, True),
        ("stroked without a width", '<svg viewBox="0 0 24 24" stroke="#000" stroke-linecap="round" stroke-linejoin="round">'
         '<path d="M0 0h4"/></svg>', REGULAR, False),
        ("butt caps", ok.replace('stroke-linecap="round"', 'stroke-linecap="butt"'), REGULAR, False),
        ("no caps (SVG default butt)", ok.replace(' stroke-linecap="round"', ""), REGULAR, False),
        ("one square cap", ok.replace('<path d=', '<path stroke-linecap="square" d='), REGULAR, False),
        ("miter joins", ok.replace('stroke-linejoin="round"', 'stroke-linejoin="miter"'), REGULAR, False),
        ("no joins (SVG default miter)", ok.replace(' stroke-linejoin="round"', ""), REGULAR, False),
        ("one bevel join in a style", ok.replace('<path d=', '<path style="stroke-linejoin: bevel" d='), REGULAR, False),
        ("a width in a style", ok.replace('<path d=', '<path style="stroke-width:2" d='), REGULAR, False),
        ("a width in a style, on the scale", ok.replace('<path d=', '<path style="stroke-width:1.75" d='), REGULAR, True),
        ("a child off the scale", ok.replace('<path d=', '<path stroke-width="2.5" d='), REGULAR, False),
        ("a group inherits", '<svg viewBox="0 0 24 24" fill="none"><g stroke="#000" stroke-width="1.75" stroke-linecap="round" '
         'stroke-linejoin="round"><path d="M0 0h4"/></g></svg>', REGULAR, True),
        ("translate", ok.replace('<path d=', '<path transform="translate(0 0)" d='), REGULAR, True),
        ("scale", ok.replace('<path d=', '<path transform="scale(2)" d='), REGULAR, False),
        ("non-scaling stroke", ok.replace('<path d=', '<path vector-effect="non-scaling-stroke" d='), REGULAR, False),
        ("a <use>", ok.replace("</svg>", '<use href="#a"/></svg>'), REGULAR, False),
        ("a <style> sheet", ok.replace("<path", "<style>path{stroke-width:2}</style><path", 1), REGULAR, False),
        ("not SVG", "<svg", REGULAR, False),
    ]
    failed = [n for n, svg, w, passes in cases if (problems(n, svg, w) == []) != passes]
    assert twin_problems("x.svg", ok, bold) == []
    assert twin_problems("x.svg", ok, bold.replace("M4 12h16", "M4 12h15"))
    assert twin_problems("x.svg", ok, ok)
    assert twin_problems("x.svg", None, bold)
    assert twin_problems("mark.svg", '<svg viewBox="0 0 24 24"><path d="M0 0h4v4z"/></svg>',
                         '<svg viewBox="0 0 24 24"><path d="M0 0h4v4z"/></svg>') == []
    for n in failed:
        print("FAIL: icon_strokes selftest:", n)
    if failed:
        return 1
    print(f"PASS: icon_strokes selftest ({len(cases)} samples, 5 twin cases)")
    return 0


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    found, counts = [], []
    for rel, weight, twins in SETS:
        files = sorted((REPO / rel).glob("*.svg"))
        if not files:
            found.append(f"{rel}: no symbols (moved? update SETS)")
            continue
        for f in files:
            label = f"{rel}/{f.name}"
            text = f.read_text(encoding="utf-8")
            if twins:
                twin = REPO / twins / f.name
                found += twin_problems(label, twin.read_text(encoding="utf-8") if twin.is_file() else None, text, twins)
            else:
                found += problems(label, text, WEIGHTS[weight])
        counts.append(f"{len(files)} in {rel} ({weight} {WEIGHTS[weight]:g}{', twins' if twins else ''})")
    for p in found:
        print("FAIL:", p)
    if not found:
        print("PASS: symbols on the 24 grid, round caps and joins (R-4.9.2): " + "; ".join(counts))
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
