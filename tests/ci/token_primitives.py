#!/usr/bin/env python3
"""A component token that equals a step of a scale refers to it (cahier des charges R-5.1.3; docs/design-system.md section 3).

  python3 -I tests/ci/token_primitives.py             check ui/tokens/tokens.json, exit 1 on any problem
  python3 -I tests/ci/token_primitives.py --selftest  the rule on fixed samples, with negative controls

The scales are defined once, as primitives (SCALES below: spacing, corner, opacity, text size, text line height). A token of
the same kind (told by its name, or by its `textScale` mark for a text size) whose value is one of its scale's steps says so
with `"ref"` (ui/tools/gen-tokens.py): Tokens.qml then binds it to the step, so moving a step moves every token on it, and a
reader of tokens.json sees the step, not a copy of its number. The UI audit of 2026-12-09 (T3) counted 71 spacing, 29 corner
and 56 opacity values: copies of a step that no reference tied to it.

A token that equals a step by coincidence (a stroke that happens to be 4, an opacity measured for a contrast) is listed in
ALLOWLIST (tests/ci/token-primitives-allowlist.txt) with its reason. An entry that no longer matches a token, or that the rule
would no longer flag, fails too, so the list cannot rot.
"""
import json
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
TOKENS = REPO / "ui" / "tokens" / "tokens.json"
ALLOWLIST = REPO / "tests" / "ci" / "token-primitives-allowlist.txt"

# The primitives of each scale, by path (docs/design-system.md sections 3, 5 and 6). Only these count as steps: a token of the
# radius group that is a role's result (radius.dockIcon: the tile role at 48 px) or none (radius.menuBar 0) is not a step.
SCALES = {
    "spacing": ("spacing.xs", "spacing.sm", "spacing.md", "spacing.lg", "spacing.xl", "spacing.xxl"),
    "radius": ("radius.small", "radius.control", "radius.highlight", "radius.artwork", "radius.group", "radius.menu",
               "radius.sheet", "radius.popover", "radius.panel", "radius.banner", "radius.dock", "radius.search",
               "radius.alert"),
    "opacity": ("opacity.o05", "opacity.o10", "opacity.o14", "opacity.o20", "opacity.o25", "opacity.o30", "opacity.o35",
                "opacity.o40", "opacity.o50", "opacity.o60", "opacity.o70", "opacity.o85"),
    "textSize": ("typography.captionSize", "typography.calloutSize", "typography.bodySize", "typography.headlineSize",
                 "typography.menuSize", "typography.titleSize", "typography.headingSmall", "typography.heading",
                 "typography.headingLarge", "typography.clockSize"),
    "lineHeight": ("typography.captionLineHeight", "typography.calloutLineHeight", "typography.bodyLineHeight"),
}

# The kind of a token, from the last part of its name. Checked in this order: "inactiveSelectionOpacity" is an opacity, and
# "rowRadius" a corner, whatever else the name holds.
KINDS = (
    ("opacity", re.compile(r"(?i)(opacity|alpha)")),
    ("radius", re.compile(r"(?i)radius")),
    ("lineHeight", re.compile(r"(?i)textlineheight$|(?<!active)lineheight$")),
    ("textSize", re.compile(r"(?i)(text|font|title|label|name|caption|callout|headline|subtitle|body|date|eyebrow|summary|"
                            r"value|message|legend|detail|readout)size$")),
    ("spacing", re.compile(r"(?i)(gap|padding|inset|margin|spacing)")),
)
NAMED_SIZE = re.compile(r"Size$")
PICTURE = re.compile(r"(?i)(glyph|icon|cell|picture|image)size$")
# Values that are not a choice on any scale: none and whole.
NOT_A_STEP = {"opacity": (0, 1), "radius": (0,), "spacing": (0,)}


def is_leaf(node):
    return isinstance(node, dict) and "value" in node


def leaves(data):
    out = []

    def walk(node, path):
        if is_leaf(node):
            out.append((".".join(path), node))
            return
        if isinstance(node, dict):
            for key, child in node.items():
                if not key.startswith("_") and isinstance(child, dict):
                    walk(child, path + [key])

    walk(data, [])
    return out


def is_number(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def kind_of(path, leaf):
    if path.startswith("color."):
        return None
    name = path.split(".")[-1]
    for kind, pattern in KINDS:
        if pattern.search(name):
            return kind
    # A size that follows Text Size is text, unless it is a picture's (an emoji's glyph, an icon).
    if leaf.get("textScale") and NAMED_SIZE.search(name) and not PICTURE.search(name):
        return "textSize"
    return None


def steps(data):
    """{kind: {value: [primitive paths]}} from the tokens."""
    by_path = dict(leaves(data))
    out = {}
    for kind, paths in SCALES.items():
        table = out.setdefault(kind, {})
        for path in paths:
            if path not in by_path:
                continue  # a scale's missing step is the generator's error (a reference to it), not this rule's
            table.setdefault(float(by_path[path]["value"]), []).append(path)
    return out


def problems(data, allowed=None):
    """(errors, flagged paths): a token equal to a step of its kind's scale with no reference."""
    allowed = allowed or {}
    table = steps(data)
    primitives = {p for paths in SCALES.values() for p in paths}
    errors, flagged = [], set()
    for path, leaf in leaves(data):
        if path in primitives or "ref" in leaf:
            continue
        kind = kind_of(path, leaf)
        value = leaf.get("value")
        if kind is None or not is_number(value) or value in NOT_A_STEP.get(kind, ()):
            continue
        match = table.get(kind, {}).get(float(value))
        if not match:
            continue
        flagged.add(path)
        if path not in allowed:
            errors.append(f"{path} is {value}, the {kind} step {' / '.join(match)}: write \"ref\": \"{match[0]}\" "
                          f"(with \"fixed\": true where the token must not follow the step's density or text size)")
    return errors, flagged


def read_allowlist(text):
    """{path: reason} from `group.name  reason` lines (# comments)."""
    out, errors = {}, []
    for n, line in enumerate(text.splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split(None, 1)
        if len(parts) < 2 or len(parts[1].strip()) < 12:
            errors.append(f"allowlist line {n}: `{line}` has no reason")
            continue
        out[parts[0]] = parts[1].strip()
    return out, errors


def check(data, allow_text):
    allowed, errors = read_allowlist(allow_text)
    found, flagged = problems(data, allowed)
    errors += found
    known = dict(leaves(data))
    for path in allowed:
        if path not in known:
            errors.append(f"allowlist: {path} is not a token")
        elif path not in flagged:
            errors.append(f"allowlist: {path} is no longer a copy of a step (it refers to one, or moved): remove its line")
    return errors


def selftest():
    def tok(**groups):
        base = {
            "spacing": {"sm": {"value": 8, "density": True, "source": "s"}, "md": {"value": 12, "density": True, "source": "s"}},
            "radius": {"control": {"value": 6, "source": "s"}, "menuBar": {"value": 0, "source": "s"}},
            "opacity": {"o10": {"value": 0.1, "source": "s"}, "o50": {"value": 0.5, "source": "s"}},
            "typography": {"bodySize": {"value": 13, "textScale": True, "source": "s"},
                           "bodyLineHeight": {"value": 17, "textScale": True, "source": "s"}},
        }
        base.update(groups)
        return base

    cases = [
        ("a gap on a step, no ref", tok(menu={"itemGap": {"value": 8, "source": "s"}}), "", 1),
        ("a gap on a step, with a ref", tok(menu={"itemGap": {"value": 8, "ref": "spacing.sm", "source": "s"}}), "", 0),
        ("a fixed ref counts", tok(menu={"itemGap": {"value": 8, "ref": "spacing.sm", "fixed": True, "source": "s"}}), "", 0),
        ("a gap off the scale", tok(menu={"itemGap": {"value": 9, "source": "s"}}), "", 0),
        ("an icon size of 8 is not spacing", tok(menu={"iconSize": {"value": 8, "source": "s"}}), "", 0),
        ("a corner on a step", tok(osd={"rowRadius": {"value": 6, "source": "s"}}), "", 1),
        ("a corner of 0 is no step", tok(osd={"cornerRadius": {"value": 0, "source": "s"}}), "", 0),
        ("an opacity on a step", tok(dock={"veilOpacity": {"value": 0.10, "source": "s"}}), "", 1),
        ("an opaque value is no step", tok(dock={"lineOpacity": {"value": 1.0, "source": "s"}}), "", 0),
        ("a text size on a step", tok(lock={"messageSize": {"value": 13, "source": "s"}}), "", 1),
        ("a textScale mark makes a text size", tok(store={"leadSize": {"value": 13, "textScale": True, "source": "s"}}), "", 1),
        ("an emoji's glyph that follows Text Size is a picture", tok(emoji={"glyphSize": {"value": 13, "textScale": True, "source": "s"}}), "", 0),
        ("a row height that follows Text Size is no text size", tok(files={"rowHeight": {"value": 13, "textScale": True, "source": "s"}}), "", 0),
        ("a line height on a step", tok(store={"bodyLineHeight": {"value": 17, "source": "s"}}), "", 1),
        ("the horizon line's height is a stroke", tok(window={"activeLineHeight": {"value": 17, "source": "s"}}), "", 0),
        ("an allowlisted copy", tok(menu={"itemGap": {"value": 8, "source": "s"}}), "menu.itemGap  a stroke that happens to be 8\n", 0),
        ("an allowlist entry with no reason", tok(menu={"itemGap": {"value": 8, "source": "s"}}), "menu.itemGap\n", 2),
        ("a stale allowlist entry", tok(menu={"itemGap": {"value": 9, "source": "s"}}), "menu.itemGap  a stroke that happens to be 8\n", 1),
        ("an allowlist entry that names no token", tok(), "menu.nothing  a stroke that happens to be 8\n", 1),
        ("a primitive is not a copy of itself", tok(), "", 0),
        ("colours are not scales", tok(color={"dark": {"gap": {"value": 8, "source": "s"}}}), "", 0),
    ]
    ok = True
    for label, data, allow, want in cases:
        got = len(check(data, allow))
        print(("PASS" if got == want else "FAIL") + f": {label} -> {got} (want {want})")
        ok &= got == want
    return 0 if ok else 1


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    data = json.loads(TOKENS.read_text(encoding="utf-8"))
    allow_text = ALLOWLIST.read_text(encoding="utf-8") if ALLOWLIST.exists() else ""
    errors = check(data, allow_text)
    if errors:
        print("token_primitives: tokens that copy a scale's step (cahier des charges R-5.1.3; docs/design-system.md section 3):\n  "
              + "\n  ".join(errors))
        return 1
    count = sum(1 for _, leaf in leaves(data) if "ref" in leaf)
    allowed, _ = read_allowlist(allow_text)
    print(f"token_primitives: ok ({count} tokens refer to a primitive; {len(allowed)} allowlisted copies)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
